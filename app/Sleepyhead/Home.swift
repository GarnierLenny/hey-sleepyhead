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
  /// The voice playing now, so its chip can show it.
  @State private var playing: URL?
  @State private var saved = SavedAlarms.shared
  @State private var settingWake = false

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
              moment(state, partner).padding(.top, 28)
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
      .sheet(item: $recording) { request in RecordSheet(model: model, partner: partner, saved: request.saved, startMinute: request.minute, focusSay: request.focusSay) }
      .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
      .sheet(isPresented: $settingWake) { NavigationStack { WakeTimeView(model: model) { settingWake = false } } }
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
      model.gate != nil, state.sent?.doneAt != nil, state.me.windowSet == false, state.partner?.windowSet == false,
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
    let zone = partner.timeZone
    let face = FaceChip(name: name, image: model.replyThumbnail)
    if state.me.windowSet == false {
      // Joined without a wake-up time: nothing can be set for you until there is one.
      VStack(alignment: .leading, spacing: 0) {
        Display("When do you need to be up?", size: 34)
        Lead("\(name) picks a secret minute in the half hour before. Nothing rings until you set it.").padding(.top, 10)
        Button {
          settingWake = true
        } label: {
          Label("Set my wake-up time", systemImage: "alarm")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 24)
      }
    } else if alarmsBlocked(state) {
      AlarmsOffCard(model: model, partner: name)
    } else if let gate = model.gate {
      VStack(alignment: .leading, spacing: 0) {
        HomeSentence {
          // A dare brings its own verb ("Do the Egyptian dance"); a sentence is typed.
          if !gate.isDare { Words("Type") }
          Button { model.replying = gate.alarmID } label: { SayChip(say: gate.say) }.buttonStyle(Pressable())
          if let next = gate.next {
            Words("or it rings again in")
            CountdownChip(to: next, fill: Palette.peach)
          } else {
            Words("to end it")
          }
        }
        Button {
          model.replying = gate.alarmID
        } label: {
          Label(gate.isDare ? "Do it and end it" : "Type it and end it", systemImage: gate.isDare ? "figure.dance" : "keyboard")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 24)
        Caption(
          gate.isDare
            ? "The camera films your dare; you choose if \(name) sees it."
            : "Emojis count. The camera films you typing; you choose if \(name) sees it.")
      }
    } else if let morning = rangMorning {
      VStack(alignment: .leading, spacing: 0) {
        HomeSentence {
          Button { path.append(.them) } label: { face }.buttonStyle(Pressable())
          Words("woke you at \(Clock.time(morning.rangAt)) with")
          Button { play(morning.voice) } label: {
            VoiceChip(duration: duration(of: morning.voice), playing: playing == morning.voice)
          }
          .buttonStyle(Pressable())
        }
        Button {
          model.replying = morning.alarmID
        } label: {
          Label("Reply to \(name)", systemImage: "video.fill")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 24)
        Caption("Only \(name) sees it.")
      }
    } else if let sent = sent(state) {
      let voice = model.sentVoice
      let sound = model.sentSound
      let minute = Clock.minuteOfDay(sent.fireAt, in: zone)
      VStack(alignment: .leading, spacing: 0) {
        // What rings, the way they'll hear it: "Sam wakes up to your voice over 🔔 Classic in 7:12:03".
        HomeSentence {
          Button { path.append(.them) } label: { face }.buttonStyle(Pressable())
          Words("wakes up to")
          if voice != nil || sound == nil {
            Words("your voice")
            Menu {
              if let voice {
                let url = SavedAlarms.shared.url(of: voice)
                Button(playing == url ? "Stop" : "Listen", systemImage: playing == url ? "stop.fill" : "play.fill") { play(url) }
              }
              Button("Record a new one", systemImage: "mic") { recording = RecordRequest(minute: minute) }
              if !saved.all.isEmpty { Button("Pick a saved one", systemImage: "tray.full") { path.append(.them) } }
            } label: {
              VoiceChip(duration: voice?.duration, playing: voice.map { playing == SavedAlarms.shared.url(of: $0) } ?? false)
            }
          }
          if let sound {
            if voice != nil { Words("over") }
            Button {
              if let url = sound.url { play(url) }
            } label: {
              Chip { Text("\(sound.emoji) \(sound.name)") }
            }
            .buttonStyle(Pressable())
            .accessibilityLabel("The \(sound.name) sound. Plays it.")
          }
          Words("in")
          let countdown = Button { recording = RecordRequest(saved: voice, minute: minute) } label: { CountdownChip(to: sent.fireAt) }
            .buttonStyle(Pressable())
          if let say = sent.say, !say.isEmpty {
            // No 🤫 here: next to their sentence it only ever wraps onto a line of its own.
            countdown
            // A dare brings its own verb ("Do the Egyptian dance").
            Words(sent.dare == true ? "and has a dare" : "and has to type")
            Button { recording = RecordRequest(saved: voice, minute: minute, focusSay: true) } label: { SayChip(say: say) }
              .buttonStyle(Pressable())
          } else {
            // The 🤫 is glued to the countdown, so it never ends up alone on a line.
            HStack(spacing: 8) {
              countdown
              Text("🤫").font(SentenceStyle.words)
            }
          }
        }
      }
    } else if partner.windowSet == false {
      // They joined but haven't picked a time: their alarm can't be set yet.
      VStack(alignment: .leading, spacing: 0) {
        HomeSentence {
          Button { path.append(.them) } label: { face }.buttonStyle(Pressable())
          Words("hasn't picked a wake-up time yet")
        }
        Caption("You'll get a notification when they do. Then record their alarm.")
      }
    } else if let next = partner.nextMorning {
      VStack(alignment: .leading, spacing: 0) {
        HomeSentence {
          Words("Wake")
          Button { path.append(.them) } label: { face }.buttonStyle(Pressable())
          Words("up \(next.name == "Today" || next.name == "Tomorrow" ? next.name.lowercased() : "on " + next.name) between")
          Button { path.append(.them) } label: {
            Chip { Text("\(Clock.time(next.start, in: zone)) and \(Clock.time(next.end, in: zone))").monospacedDigit() }
          }
          .buttonStyle(Pressable())
        }
        Button {
          recording = RecordRequest()
        } label: {
          Label("Record \(name)'s alarm", systemImage: "mic.fill")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 24)
        if !saved.all.isEmpty {
          Button("or send a saved one · \(saved.all.count)") { path.append(.them) }
            .buttonStyle(QuietStyle(muted: true))
            .frame(maxWidth: .infinity)
        }
        // Sending is never a duty: their phone rings anyway (Scheduler.backupPlan).
        Caption(
          "Busy tonight? \(name)'s backup rings at \(Clock.time(next.end, in: zone)) with \(model.hasSentOnce ? "your last alarm" : "a normal tone")."
        )
      }
    } else {
      HomeSentence {
        Button { path.append(.them) } label: { face }.buttonStyle(Pressable())
        Words("has every morning off for now.")
      }
    }
  }

  /// How long a voice file lasts, for its chip.
  private func duration(of url: URL) -> TimeInterval? {
    (try? AVAudioPlayer(contentsOf: url)).map(\.duration)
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
    if alarmsBlocked(state) || state.me.windowSet == false {
      EmptyView()  // the card above already says nothing will ring
    } else if model.gate != nil || rangMorning != nil {
      // Your morning has the stage: their alarm waits down here.
      QuietRow(
        icon: "🎙", title: sent(state) == nil ? "\(name)'s alarm · not set" : "\(name)'s alarm · set",
        detail: sent(state) == nil ? "Record it tonight, or send a saved one." : "You wake \(name) next."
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

  /// Plays a voice, or stops it if it's the one playing. Its chip follows.
  private func play(_ url: URL) {
    if playing == url {
      player?.stop()
      playing = nil
      return
    }
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
    playing = url
    let length = player?.duration ?? 0
    Task {
      try? await Task.sleep(for: .seconds(length + 0.1))
      if playing == url { playing = nil }
    }
  }
}

// MARK: Home's pieces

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
