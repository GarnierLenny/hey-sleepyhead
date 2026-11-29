import AVFoundation
import SwiftUI

// Home leads with them: their face, their clock, where things stand in one sentence, one thing to do. Below, the
// mornings you've had together. Your own range is one quiet row.

struct Clip: Identifiable {
  let url: URL
  var created: Date?
  /// My own reply, not theirs.
  var mine = false
  var id: URL { url }
}

struct HomeView: View {
  let model: AppModel
  @State private var path: [Side] = []
  @State private var recording: RecordRequest?
  @State private var showSettings = false
  @State private var clip: Clip?
  @State private var recordAfterClip = false
  @State private var player: AVAudioPlayer?
  @State private var saved = SavedAlarms.shared

  enum Side: Hashable { case you, them, mornings }

  var body: some View {
    if let state = model.state, let partner = state.partner {
      NavigationStack(path: $path) {
        GeometryReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 0) {
              HStack {
                Wordmark()
                Spacer()
                CircleIcon(symbol: "gearshape", label: "Settings", fill: Palette.ground) { showSettings = true }
              }
              PartnerRow(model: model, partner: partner, ring: sent(state) != nil).padding(.top, 20)
              moment(state, partner).padding(.top, 24)
              mornings(state, partner)
              askRow(state, partner)
              Spacer(minLength: 24)
              quietRow(state, partner)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(minHeight: proxy.size.height)
            .animation(.settle, value: layoutKey(state))
          }
          .scrollBounceBehavior(.basedOnSize)
        }
        // An early-morning sky behind the logo and them, gone before the first sentence.
        .background(alignment: .top) { MorningWash().frame(height: 380).ignoresSafeArea(edges: .top) }
        .background(Palette.ground)
        .refreshable { await model.refresh() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Side.self) { side in
          switch side {
          case .you: YouView(model: model)
          case .them: SamView(model: model, partner: partner)
          case .mornings: MorningsView(model: model, partner: partner) { open($0) }
          }
        }
      }
      .tint(Palette.violet)
      .sheet(item: $recording) { request in RecordSheet(model: model, partner: partner, saved: request.saved) }
      .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
      .fullScreenCover(item: $clip, onDismiss: startRecordingIfAsked) { clip in
        ClipView(url: clip.url, partner: partner, repliedAt: clip.created, mine: clip.mine) {
          recordAfterClip = true
          self.clip = nil
        }
      }
      .task(id: state.reply?.id) {
        await model.loadReplyThumbnail()
        // Their newest reply opens full screen, once.
        if let reply = model.takeNewReply() { open(reply) }
      }
      .sensoryFeedback(.impact(weight: .medium), trigger: recording?.id) { (_: UUID?, new: UUID?) -> Bool in new != nil }
    }
  }

  private func open(_ reply: ReplyRef) {
    Task {
      if let url = try? await model.downloadReply(reply) { clip = Clip(url: url, created: reply.created, mine: reply.mine) }
    }
  }

  private func startRecordingIfAsked() {
    if recordAfterClip {
      recordAfterClip = false
      recording = RecordRequest()
    }
  }

  private func sent(_ state: PairState) -> AlarmRef? { state.sent.flatMap { $0.fireAt > .now ? $0 : nil } }

  /// Everything that adds, removes or reshapes a block on Home.
  private func layoutKey(_ state: PairState) -> [Bool] {
    [
      alarmsBlocked(state), model.notifications == .notDetermined, model.camera == .notDetermined, model.morning != nil,
      model.hasReplied, state.sent != nil, state.incoming != nil, state.reply != nil, model.replies.isEmpty,
      model.gate != nil, state.sent?.doneAt != nil,
    ]
  }

  /// Alarms are off and it matters: someone could be counting on this phone to ring.
  private func alarmsBlocked(_ state: PairState) -> Bool {
    model.alarms != .authorized && (model.startedThePair || model.hasSentOnce || state.incoming != nil)
  }

  private var rangMorning: AppModel.Morning? { model.hasReplied ? nil : model.morning }

  // MARK: Where things stand, and the one thing to do

  @ViewBuilder
  private func moment(_ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    if alarmsBlocked(state) {
      AlarmsOffCard(model: model, partner: name)
    } else if let gate = model.gate {
      Moment(title: "\(name) isn't done with you.") {
        let left = gate.comebacks.filter { $0 > .now }.count
        Text(gate.next.map { "It rings again at \(Clock.time($0)), and every 3 minutes, until you type:" } ?? "Last ring. Type it to end it:")
          .font(.body)
          .foregroundStyle(Palette.secondary)
        VStack(spacing: 8) {
          Text(gate.say).font(.system(size: 34, weight: .semibold, design: .rounded)).multilineTextAlignment(.center)
          Text("\(left) \(left == 1 ? "ring" : "rings") left · emojis count").font(.footnote).foregroundStyle(Palette.peachInk)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Palette.peach, in: RoundedRectangle(cornerRadius: 24))
        .padding(.top, 16)
        Button {
          model.replying = gate.alarmID
        } label: {
          Label("Type it and end it", systemImage: "keyboard")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 20)
        Caption("The camera films you typing. You choose if \(name) sees it.")
      }
    } else if let morning = rangMorning {
      Moment(title: "\(name) woke you at \(Clock.time(morning.rangAt)).") {
        Button {
          play(morning.voice)
        } label: {
          HStack(spacing: 12) {
            Image(systemName: "play.fill")
              .font(.footnote)
              .foregroundStyle(Palette.peachInk)
              .frame(width: 36, height: 36)
              .background(Palette.ground, in: Circle())
            Text("Hear it again").font(.body.weight(.semibold)).foregroundStyle(Palette.peachInk)
          }
          .padding(.leading, 8)
          .padding(.trailing, 18)
          .padding(.vertical, 8)
          .background(Palette.peach, in: Capsule())
        }
        .buttonStyle(Pressable())
        Button {
          model.replying = morning.alarmID
        } label: {
          Label("Reply to \(name)", systemImage: "video.fill")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 20)
        Caption("Only \(name) sees it.")
      }
    } else if let sent = sent(state) {
      // One sentence, the countdown in the middle of it.
      Moment(title: "Your voice wakes \(name) up in") {
        Countdown(
          to: sent.fireAt,
          caption: "at \(Clock.time(sent.fireAt, in: partner.timeZone))\(Clock.sameClock(as: partner.timeZone) ? "" : " their time")")
        Text("But \(name) doesn't know that 🤫")
          .font(.system(size: 22, weight: .semibold, design: .rounded))
          .foregroundStyle(Palette.ink)
          .padding(.top, 8)
        if let say = sent.say, !say.isEmpty {
          VStack(alignment: .leading, spacing: 2) {
            Text("\(name) will have to type").font(.footnote.weight(.semibold)).foregroundStyle(Palette.peachInk)
            Text(say).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 14)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.peach, in: RoundedRectangle(cornerRadius: 20))
          .padding(.top, 16)
        }
        Button("Change it") { recording = RecordRequest() }
          .buttonStyle(QuietStyle(muted: true))
          .frame(maxWidth: .infinity)
          .padding(.top, 4)
      }
    } else if let next = partner.nextMorning {
      Moment(title: "Wake \(name) up.") {
        let day = next.name == "Tomorrow" || next.name == "Today" ? "" : " on \(next.name)"
        Text("\(name) wakes between \(Clock.time(next.start, in: partner.timeZone)) and \(Clock.time(next.end, in: partner.timeZone))\(day)\(Clock.sameClock(as: partner.timeZone) ? "" : ", their time"). Nothing from you yet.")
          .font(.body)
          .foregroundStyle(Palette.secondary)
        Button {
          recording = RecordRequest()
        } label: {
          Label("Record \(name)'s alarm", systemImage: "mic.fill")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 20)
        if !saved.all.isEmpty {
          Button("or send a saved one · \(saved.all.count)") { path.append(.them) }
            .buttonStyle(QuietStyle(muted: true))
            .frame(maxWidth: .infinity)
        }
      }
    } else {
      Moment(title: "\(name) is off for now.") {
        Text("Every one of \(name)'s mornings is switched off. Nothing to set.").font(.body).foregroundStyle(Palette.secondary)
      }
    }
  }

  // MARK: The mornings together

  @ViewBuilder
  private func mornings(_ state: PairState, _ partner: Person) -> some View {
    let next = sent(state).map { Clock.time($0.fireAt, in: partner.timeZone) }
    if !model.replies.isEmpty || next != nil {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline) {
          Text("Mornings").font(.system(size: 22, weight: .semibold))
          Spacer()
          if !model.replies.isEmpty {
            Button("See all") { path.append(.mornings) }.buttonStyle(QuietStyle(muted: true))
          }
        }
        ScrollView(.horizontal) {
          HStack(spacing: 10) {
            if let next { SealedTile(time: next) }
            ForEach(model.replies.prefix(10)) { reply in
              Button {
                open(reply)
              } label: {
                MorningTile(model: model, reply: reply, name: partner.name, zone: partner.timeZone)
              }
              .buttonStyle(Pressable(scale: 0.96))
            }
          }
          .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
      }
      .padding(.top, 32)
    }
  }

  // MARK: One ask at a time, quietly

  @ViewBuilder
  private func askRow(_ state: PairState, _ partner: Person) -> some View {
    if alarmsBlocked(state) || model.gate != nil || rangMorning != nil {
      EmptyView()
    } else if model.notifications == .notDetermined, model.startedThePair || model.hasSentOnce {
      AskRow(
        symbol: "bell", title: "Get \(partner.name)'s alarm on time.",
        detail: "A notification lets your phone set it the moment it's recorded.", action: "Turn on"
      ) { await model.askNotifications() }
      .padding(.top, 24)
    } else if model.camera == .notDetermined, let incoming = state.incoming, incoming.fireAt > .now {
      AskRow(symbol: "video", title: "Replying uses your camera.", detail: "Allow it now, not half asleep.", action: "Allow") {
        await model.askCamera()
      }
      .padding(.top, 24)
    }
  }

  // MARK: The other side, in one quiet row

  @ViewBuilder
  private func quietRow(_ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    if alarmsBlocked(state) {
      EmptyView()  // the card above already says nothing will ring
    } else if model.gate != nil || rangMorning != nil {
      // Your morning has the stage: their alarm waits down here.
      QuietRow(
        icon: "🎙", title: sent(state) == nil ? "\(name)'s alarm · not set" : "\(name)'s alarm · set",
        detail: sent(state) == nil ? "Record it tonight, or send a saved one." : "Your voice wakes \(name) next."
      ) { path.append(.them) }
    } else if let next = state.me.nextMorning {
      let set = state.incoming.map { $0.fireAt > .now } ?? false
      QuietRow(
        icon: set ? "🔒" : "⏰",
        title: "Your alarm · \(next.name.lowercased()) \(Clock.time(next.start)) to \(Clock.time(next.end))",
        detail: set ? "\(name) set it. You find out when it rings." : "Nothing from \(name) yet: your backup rings at \(Clock.time(next.end))."
      ) { path.append(.you) }
    } else {
      QuietRow(icon: "⏰", title: "Your alarm · every day is off", detail: "Tap to turn a morning on.") { path.append(.you) }
    }
  }

  private func play(_ url: URL) {
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
  }
}

// MARK: Home's pieces

/// Them: face, name, and what their clock says.
struct PartnerRow: View {
  let model: AppModel
  let partner: Person
  var ring = false

  var body: some View {
    HStack(spacing: 14) {
      Avatar(name: partner.name, image: model.replyThumbnail, size: 64, ring: ring)
      VStack(alignment: .leading, spacing: 2) {
        Text(partner.name).font(.system(size: 22, weight: .semibold)).foregroundStyle(Palette.ink)
        TimelineView(.everyMinute) { context in
          Text(partner.presence(at: context.date)).font(.body).foregroundStyle(Palette.secondary)
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }
}

/// A title, then whatever belongs under it.
struct Moment<Content: View>: View {
  let title: String
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Display(title, size: 34)
      VStack(alignment: .leading, spacing: 0) { content }.padding(.top, 8)
    }
    .transition(.step)
  }
}

struct Caption: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(.footnote).foregroundStyle(Palette.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12)
  }
}

/// The other side of things, in one line you can tap.
struct QuietRow: View {
  let icon: String
  let title: String
  let detail: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Text(icon).font(.body)
        VStack(alignment: .leading, spacing: 1) {
          Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Palette.ink)
          Text(detail).font(.footnote).foregroundStyle(Palette.secondary)
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary.opacity(0.6))
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 14)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 20))
    }
    .buttonStyle(Pressable(scale: 0.98))
  }
}

/// Alarms are off while this phone is counted on to ring: said loudly, with the way out. Dark in both themes.
struct AlarmsOffCard: View {
  let model: AppModel
  var partner: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 14) {
        Image(systemName: "bell.slash")
          .font(.title3)
          .foregroundStyle(.white)
          .frame(width: 44, height: 44)
          .background(.white.opacity(0.12), in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 6) {
          Text("Alarms are off.").font(.system(.title2, design: .rounded, weight: .semibold)).foregroundStyle(.white)
          Text(partner.map { "Nothing will ring tomorrow, not \($0)'s voice and not your backup." } ?? "Nothing will ring tomorrow, not even your backup.")
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Button {
        if model.alarms == .notDetermined { Task { await model.askAlarms() } } else { AppModel.openSettings() }
      } label: {
        Text(model.alarms == .notDetermined ? "Allow alarms" : "Open Settings")
          .font(.callout.weight(.bold))
          .foregroundStyle(Color(hex: 0x17132A))
          .frame(maxWidth: .infinity, minHeight: 48)
          .background(.white, in: Capsule())
      }
      .buttonStyle(Pressable())
    }
    .padding(18)
    .background(Palette.alertCard, in: RoundedRectangle(cornerRadius: 26))
  }
}

/// A permission asked on Home, with its reason, one at a time.
struct AskRow: View {
  let symbol: String
  let title: String
  let detail: String
  let action: String
  let run: () async -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: symbol).font(.title3).foregroundStyle(Palette.violet).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
        Text(detail).font(.subheadline).foregroundStyle(Palette.secondary)
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Button(action) { Task { await run() } }.buttonStyle(SmallPillStyle())
    }
    .padding(.vertical, 10)
    .padding(.leading, 16)
    .padding(.trailing, 10)
    .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 20))
  }
}

// MARK: Settings

struct SettingsSheet: View {
  let model: AppModel
  @State private var confirmUnpair = false
  @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker("Look", selection: $appearance) {
            ForEach(Appearance.allCases) { Text($0.label).tag($0.rawValue) }
          }
          .pickerStyle(.segmented)
          .listRowBackground(Color.clear)
          .listRowInsets(EdgeInsets())
        } header: {
          Text("Look")
        } footer: {
          Text("Phone follows your iPhone's light and dark setting.")
        }
        if let partner = model.state?.partner {
          Section("Your pair") {
            LabeledContent("Paired with", value: partner.name)
            if let code = model.state?.code { LabeledContent("Code", value: code) }
          }
        }
        Section {
          Link("Privacy", destination: Api.base.appending(path: "privacy"))
          Link("Help", destination: Api.base.appending(path: "support"))
        }
        Section {
          Button("Unpair and delete everything", role: .destructive) { confirmUnpair = true }
        } footer: {
          Text("Deletes both of you, every voice and every reply.")
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
      .confirmationDialog("Unpair from \(model.state?.partner?.name ?? "them")?", isPresented: $confirmUnpair, titleVisibility: .visible) {
        Button("Unpair and delete", role: .destructive) {
          Task {
            await model.unpair()
            dismiss()
          }
        }
      } message: {
        Text("This can't be undone.")
      }
    }
  }
}

/// The time left until their alarm rings, ticking every second.
struct Countdown: View {
  let to: Date
  var caption = "until it rings"

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let left = max(0, Int(to.timeIntervalSince(context.date)))
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text(Countdown.clock(left))
          .font(.system(size: 34, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(Palette.violetText)
          .contentTransition(.numericText(countsDown: true))
          .animation(.settle, value: left)
        Text(caption).font(.body).foregroundStyle(Palette.secondary)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Rings in \(left / 3600) hours \(left % 3600 / 60) minutes")
    }
  }

  /// "15:58:12", or "58:12" in the last hour.
  static func clock(_ seconds: Int) -> String {
    let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
  }
}
