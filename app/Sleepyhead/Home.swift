import AVFoundation
import SwiftUI

// Home answers one question: will I wake up, and to what? It has one thing to do at a time.

struct Clip: Identifiable {
  let url: URL
  var id: URL { url }
}

struct HomeView: View {
  let model: AppModel
  @State private var recording = false
  @State private var showSettings = false
  @State private var clip: Clip?
  @State private var recordAfterClip = false
  @State private var player: AVAudioPlayer?

  /// Which moment of the day Home is in.
  private enum Moment {
    case comingBack(Gate)  // you pressed Stop, but there's a sentence to type: it rings again
    case morning(AppModel.Morning)  // their voice rang and you haven't answered yet
    case sentTonight(AlarmRef)  // you've recorded: nothing left to do
    case theyAreWaiting  // you just joined and haven't recorded yet
    case tonight  // the usual: record their alarm
  }

  var body: some View {
    if let state = model.state, let partner = state.partner {
      let moment = moment(state)
      GeometryReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            HStack {
              Wordmark()
              Spacer()
              CircleIcon(symbol: "gearshape", label: "Settings") { showSettings = true }
            }
            VStack(alignment: .leading, spacing: 0) { headline(moment, state, partner) }.padding(.top, 24)
            statusCard(moment, state, partner).padding(.top, 22)
            askRow(moment, state, partner)
            Spacer(minLength: 24)
            primary(moment, partner).frame(maxWidth: .infinity)
            Spacer(minLength: 24)
            replyStrip(state, partner)
          }
          .padding(.horizontal, 20)
          .padding(.top, 8)
          .padding(.bottom, 16)
          .frame(minHeight: proxy.size.height)
          // A card or an ask leaving makes room smoothly instead of jumping.
          .animation(.settle, value: layoutKey(state))
        }
        .scrollBounceBehavior(.basedOnSize)
      }
      .background(Palette.ground)
      .refreshable { await model.refresh() }
      .fullScreenCover(isPresented: $recording) { RecordFlow(model: model, partner: partner) }
      .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
      .sheet(item: $clip, onDismiss: startRecordingIfAsked) { clip in
        ClipView(url: clip.url, partner: partner, repliedAt: state.reply?.created) {
          recordAfterClip = true
          self.clip = nil
        }
      }
      .task(id: state.reply?.id) { await model.loadReplyThumbnail() }
      .sensoryFeedback(.impact(weight: .medium), trigger: recording) { _, opening in opening }
    }
  }

  /// Everything that adds or removes a block on Home.
  private func layoutKey(_ state: PairState) -> [Bool] {
    [
      alarmsBlocked(state), model.notifications == .notDetermined, model.camera == .notDetermined, model.morning != nil,
      model.hasReplied, state.sent != nil, state.incoming != nil, state.reply != nil, model.replyThumbnail != nil,
      model.gate != nil, state.sent?.doneAt != nil,
    ]
  }

  private func startRecordingIfAsked() {
    if recordAfterClip {
      recordAfterClip = false
      recording = true
    }
  }

  private func moment(_ state: PairState) -> Moment {
    if let gate = model.gate { return .comingBack(gate) }
    if let morning = model.morning, !model.hasReplied { return .morning(morning) }
    if let sent = state.sent, sent.fireAt > .now { return .sentTonight(sent) }
    if !model.startedThePair, !model.hasSentOnce { return .theyAreWaiting }
    return .tonight
  }

  /// Alarms are off and it matters: someone could be counting on this phone to ring.
  private func alarmsBlocked(_ state: PairState) -> Bool {
    model.alarms != .authorized && (model.startedThePair || model.hasSentOnce || state.incoming != nil)
  }

  // MARK: Headline

  @ViewBuilder
  private func headline(_ moment: Moment, _ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    let zone = partner.timeZone
    switch moment {
    case .comingBack:
      Display("\(name) isn't done with you.")
      Lead("Stop only bought you 3 minutes.").padding(.top, 10)
    case .morning(let morning):
      Display(Text("\(name) woke you at \(Text(Clock.time(morning.rangAt)).foregroundStyle(Palette.violetText))."))
      Lead("Hear it again, or answer before the day starts.").padding(.top, 10)
    case .sentTonight(let sent):
      Display("\(name)'s alarm is set.")
      Lead(
        Clock.sameClock(as: zone)
          ? "\(name) wakes up to you at \(Clock.time(sent.fireAt)). No idea it's coming."
          : "\(name) wakes up to you at \(Clock.time(sent.fireAt, in: zone)) their time, \(Clock.time(sent.fireAt)) for you. No idea it's coming."
      )
      .padding(.top, 10)
    case .theyAreWaiting:
      Display("\(name)'s waiting.")
      Lead("Wake \(name) up tomorrow. " + windowLine(partner)).padding(.top, 10)
    case .tonight:
      Display("Wake \(name) up.")
      Lead(windowLine(partner)).padding(.top, 10)
    }
  }

  private func windowLine(_ partner: Person) -> String {
    let zone = partner.timeZone
    let from = Clock.next(partner.window.start, in: zone), to = Clock.next(partner.window.end, in: zone)
    let theirs = "\(partner.name) wakes between \(Clock.time(from, in: zone)) and \(Clock.time(to, in: zone))"
    return Clock.sameClock(as: zone) ? "\(theirs)." : "\(theirs) their time. That's \(Clock.time(from)) to \(Clock.time(to)) for you."
  }

  // MARK: The card: what waits for you

  @ViewBuilder
  private func statusCard(_ moment: Moment, _ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    let window = state.me.window
    let between = "between \(Clock.time(minute: window.start, in: .current)) and \(Clock.time(minute: window.end, in: .current))"
    if alarmsBlocked(state) {
      AlarmsOffCard(model: model, partner: name)
    } else if case .comingBack(let gate) = moment {
      HStack(alignment: .top, spacing: 14) {
        Image(systemName: "alarm")
          .font(.title3)
          .foregroundStyle(Palette.violet)
          .frame(width: 44, height: 44)
          .background(Palette.ground, in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(
            gate.next.map { "It comes back at \(Text(Clock.time($0)).foregroundStyle(Palette.violetText))." }
              ?? "That was the last ring."
          )
          .font(.headline)
          .foregroundStyle(Palette.ink)
          Text("And every 3 minutes after, until you type what \(name) wrote. Five times at most.")
            .font(.subheadline)
            .foregroundStyle(Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 26))
      .accessibilityElement(children: .combine)
    } else if case .morning(let morning) = moment {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 14) {
          Button {
            play(morning.voice)
          } label: {
            Image(systemName: "play.fill")
              .foregroundStyle(Palette.onViolet)
              .frame(width: 52, height: 52)
              .background(Palette.violet, in: Circle())
          }
          .buttonStyle(Pressable(scale: 0.93))
          .accessibilityLabel("Play \(name)'s message")
          Bars()
          Spacer(minLength: 0)
        }
        Text("\(name)'s message").font(.headline).foregroundStyle(Palette.ink).padding(.top, 10)
        Text("It's yours to keep until \(name) records the next one.").font(.subheadline).foregroundStyle(Palette.secondary)
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 26))
    } else if let incoming = state.incoming, incoming.fireAt > .now {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          // Decorative: the real voice and minute are never drawn under the blur.
          Bars().blur(radius: 5).opacity(0.75)
          Spacer()
          Label("Sealed", systemImage: "lock.fill")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Palette.violetText)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(Palette.ground, in: Capsule())
        }
        Text("\(name) set your alarm.").font(.headline).foregroundStyle(Palette.ink).padding(.top, 8)
        Text("It rings \(between). What \(name) says, and when, you find out then.")
          .font(.subheadline)
          .foregroundStyle(Palette.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 26))
      .accessibilityElement(children: .combine)
    } else {
      HStack(alignment: .top, spacing: 14) {
        Image(systemName: "bell")
          .font(.title3)
          .foregroundStyle(Palette.violet)
          .frame(width: 44, height: 44)
          .background(Palette.lavender, in: Circle())
        VStack(alignment: .leading, spacing: 4) {
          Text("Nothing from \(name) yet.").font(.headline).foregroundStyle(Palette.ink)
          Text(
            "If \(name) forgets, your backup rings at \(Text(Clock.time(minute: window.end, in: .current)).bold().foregroundStyle(Palette.ink)) with \(model.hasLastVoice ? "\(name)'s last message" : "a normal tone"). Never a silent morning."
          )
          .font(.subheadline)
          .foregroundStyle(Palette.secondary)
          .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.border))
      .accessibilityElement(children: .combine)
    }
  }

  // MARK: One ask at a time, each with its reason

  @ViewBuilder
  private func askRow(_ moment: Moment, _ state: PairState, _ partner: Person) -> some View {
    if alarmsBlocked(state) {
      EmptyView()
    } else if case .comingBack = moment {
      EmptyView()  // one job right now: type it
    } else if model.notifications == .notDetermined, model.startedThePair || model.hasSentOnce {
      AskRow(
        symbol: "bell", title: "Get \(partner.name)'s alarm on time.",
        detail: "A notification lets your phone set it the moment it's recorded.", action: "Turn on"
      ) { await model.askNotifications() }
    } else if model.camera == .notDetermined, let incoming = state.incoming, incoming.fireAt > .now {
      AskRow(
        symbol: "video", title: "Replying uses your camera.", detail: "Allow it now, not half asleep.", action: "Allow"
      ) { await model.askCamera() }
    }
  }

  // MARK: The one thing to do

  @ViewBuilder
  private func primary(_ moment: Moment, _ partner: Person) -> some View {
    let name = partner.name
    switch moment {
    case .comingBack(let gate):
      VStack(spacing: 10) {
        Button {
          model.replying = gate.alarmID
        } label: {
          Label("Type it and end it", systemImage: "keyboard")
        }
        .buttonStyle(PillStyle())
        Text(
          model.camera == .denied || model.camera == .restricted
            ? "Typing only: the camera is off." : "The camera films you while you type. You choose if it's sent."
        )
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .multilineTextAlignment(.center)
      }
    case .morning(let morning):
      VStack(spacing: 10) {
        Button {
          model.replying = morning.alarmID
        } label: {
          Label("Reply on camera", systemImage: "video.fill")
        }
        .buttonStyle(PillStyle())
        Text("Only \(name) sees it.").font(.subheadline).foregroundStyle(Palette.secondary)
        Button {
          recording = true
        } label: {
          HStack(spacing: 12) {
            // Already recorded for tonight (they sleep earlier than you): the row says so.
            let set = model.state?.sent.map { $0.fireAt > .now } ?? false
            Image(systemName: set ? "checkmark" : "mic").foregroundStyle(Palette.violet)
            Text(set ? "\(name)'s alarm is set. Record a new one" : "Tonight: record \(name)'s alarm")
              .font(.callout.weight(.semibold))
              .foregroundStyle(Palette.ink)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.secondary)
          }
          .padding(.horizontal, 16)
          .frame(minHeight: 60)
          .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.border))
        }
        .buttonStyle(Pressable(scale: 0.98))
        .padding(.top, 18)
      }
    case .sentTonight:
      VStack(spacing: 8) {
        Image(systemName: "checkmark")
          .font(.title2.weight(.bold))
          .foregroundStyle(Palette.violet)
          .frame(width: 64, height: 64)
          .background(Palette.lavender, in: Circle())
          .accessibilityHidden(true)
        Text("Done for tonight.").font(.system(.title2, design: .rounded, weight: .semibold)).foregroundStyle(Palette.ink)
        Text("Go to sleep.").font(.subheadline).foregroundStyle(Palette.secondary)
        Button("Record a new one") { recording = true }.buttonStyle(SmallPillStyle(prominent: false)).padding(.top, 8)
      }
    case .theyAreWaiting, .tonight:
      VStack(spacing: 12) {
        Button {
          recording = true
        } label: {
          Ball()
        }
        .buttonStyle(Pressable(scale: 0.93, bouncy: true))
        .accessibilityLabel("Record \(name)'s alarm")
        Text("Record \(name)'s alarm").font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
        if case .theyAreWaiting = moment {
          Text("\(name) won't know what or when.").font(.subheadline).foregroundStyle(Palette.secondary)
        }
      }
    }
  }

  // MARK: Their reply to you

  @ViewBuilder
  private func replyStrip(_ state: PairState, _ partner: Person) -> some View {
    if let reply = state.reply {
      Button {
        Task { if let url = try? await model.downloadReply(reply) { clip = Clip(url: url) } }
      } label: {
        HStack(spacing: 14) {
          Group {
            if let face = model.replyThumbnail {
              Image(uiImage: face).resizable().scaledToFill()
            } else {
              CameraStandIn.room
            }
          }
          .frame(width: 72, height: 96)
          .clipShape(RoundedRectangle(cornerRadius: 14))
          .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 3) {
            Text("\(partner.name) woke up to you.").font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
            Text("\(Clock.time(reply.created, in: partner.timeZone)) \(partner.name)'s time")
              .font(.subheadline)
              .foregroundStyle(Palette.secondary)
          }
          Spacer(minLength: 0)
          Image(systemName: "play.fill")
            .foregroundStyle(Palette.violetText)
            .frame(width: 44, height: 44)
            .background(Palette.lavender, in: Circle())
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.border))
      }
      .buttonStyle(Pressable(scale: 0.98))
      .accessibilityLabel("Watch \(partner.name)'s reply")
    } else if let done = state.sent?.doneAt {
      // They typed the sentence but kept the clip: at least you know it worked.
      Label("\(partner.name) typed it at \(Clock.time(done, in: partner.timeZone)). They're up.", systemImage: "checkmark.circle")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity)
    } else if !model.hasSentOnce || state.sent != nil {
      Text("\(partner.name)'s reply shows up here once you've woken them.")
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
  }

  private func play(_ url: URL) {
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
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
    .padding(.leading, 14)
    .padding(.trailing, 10)
    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.border))
    .padding(.top, 10)
  }
}

// MARK: Settings

struct SettingsSheet: View {
  let model: AppModel
  @State private var latest = Clock.date(forMinute: 390)
  @State private var loaded = false
  @State private var confirmUnpair = false
  #if DEBUG
    @State private var debugNote: String?
  #endif
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          DatePicker("I need to be up by", selection: $latest, displayedComponents: .hourAndMinute)
        } header: {
          Text("Your mornings")
        } footer: {
          Text("Your alarm rings at a secret minute in the half hour before.")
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
        #if DEBUG
          // ponytail: temporary test levers. They don't exist in the App Store build; delete once testing is done.
          Section {
            Button("Ring in 20 seconds, with a sentence") {
              Task {
                debugNote =
                  await Scheduler.debugRing()
                  ? "Set for \(Clock.time(.now.addingTimeInterval(20))). It rings in 20 seconds, then every minute until you type \"I'm up, I promise\". Lock the phone or stay here."
                  : "Couldn't set it. Are alarms allowed?"
              }
            }
            Button("Open the typing screen now") {
              dismiss()
              Task {
                try? await Task.sleep(for: .milliseconds(600))  // let this sheet leave first
                model.debugOpenTyping()
              }
            }
          } header: {
            Text("Debug")
          } footer: {
            Text(debugNote ?? "Only in builds installed from the Mac. Never in the App Store version.")
          }
        #endif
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
      .task {
        if let end = model.state?.me.window.end { latest = Clock.date(forMinute: end) }
        loaded = true
      }
      .onChange(of: latest) {
        guard loaded else { return }
        let end = Clock.minute(of: latest)
        let window = Window(start: max(0, end - 30), end: end)
        if window != model.state?.me.window { Task { await model.setWindow(window) } }
      }
    }
  }
}
