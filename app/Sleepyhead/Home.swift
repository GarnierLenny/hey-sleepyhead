import AVFoundation
import SwiftUI

// Home: your side and their side, the same two cards every time. Each opens its own screen.

struct Clip: Identifiable {
  let url: URL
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

  enum Side: Hashable { case you, them }

  var body: some View {
    if let state = model.state, let partner = state.partner {
      NavigationStack(path: $path) {
        GeometryReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 0) {
              HStack {
                Wordmark()
                Spacer()
                CircleIcon(symbol: "gearshape", label: "Settings") { showSettings = true }
              }
              topLine(state, partner).padding(.top, 14)
              youCard(state, partner).padding(.top, 14)
              theirCard(state, partner).padding(.top, 12)
              askRow(state, partner)
              Spacer(minLength: 24)
              replyStrip(state, partner)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(minHeight: proxy.size.height)
            .animation(.settle, value: layoutKey(state))
          }
          .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.ground)
        .refreshable { await model.refresh() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Side.self) { side in
          switch side {
          case .you: YouView(model: model)
          case .them: SamView(model: model, partner: partner)
          }
        }
      }
      .tint(Palette.violet)
      .sheet(item: $recording) { request in RecordSheet(model: model, partner: partner, saved: request.saved) }
      .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
      .sheet(item: $clip, onDismiss: startRecordingIfAsked) { clip in
        ClipView(url: clip.url, partner: partner, repliedAt: state.reply?.created) {
          recordAfterClip = true
          self.clip = nil
        }
      }
      .task(id: state.reply?.id) { await model.loadReplyThumbnail() }
      .sensoryFeedback(.impact(weight: .medium), trigger: recording?.id) { _, new in new != nil }
    }
  }

  private func startRecordingIfAsked() {
    if recordAfterClip {
      recordAfterClip = false
      recording = RecordRequest()
    }
  }

  /// Everything that adds, removes or reshapes a block on Home.
  private func layoutKey(_ state: PairState) -> [Bool] {
    [
      alarmsBlocked(state), model.notifications == .notDetermined, model.camera == .notDetermined, model.morning != nil,
      model.hasReplied, state.sent != nil, state.incoming != nil, state.reply != nil, model.replyThumbnail != nil,
      model.gate != nil, state.sent?.doneAt != nil,
    ]
  }

  /// Alarms are off and it matters: someone could be counting on this phone to ring.
  private func alarmsBlocked(_ state: PairState) -> Bool {
    model.alarms != .authorized && (model.startedThePair || model.hasSentOnce || state.incoming != nil)
  }

  private var rangMorning: AppModel.Morning? { model.hasReplied ? nil : model.morning }

  // MARK: The line on top

  private func topLine(_ state: PairState, _ partner: Person) -> some View {
    let me = state.me
    let line: String
    var color = Palette.secondary
    if model.gate != nil {
      line = "\(partner.name) isn't done with you."
      color = Palette.violetText
    } else if rangMorning != nil {
      line = "Good morning."
    } else if alarmsBlocked(state) {
      line = "Nothing will ring tomorrow."
      color = Palette.ink
    } else if let morning = me.nextMorning {
      // Roughly, never the minute: that's their secret.
      line =
        state.incoming.map { $0.fireAt > .now } == true
        ? "Your alarm rings \(Clock.roughly(until: morning.start, in: me.timeZone))."
        : "Your backup rings \(Clock.roughly(until: morning.end, in: me.timeZone))."
    } else {
      line = "Every morning is off."
    }
    return Text(line).font(.headline).foregroundStyle(color).contentTransition(.opacity)
  }

  // MARK: Your card

  @ViewBuilder
  private func youCard(_ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    if alarmsBlocked(state) {
      AlarmsOffCard(model: model, partner: name)
    } else if let gate = model.gate {
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Overline("You · \(name) isn't done")
          Spacer()
          Tag(text: "Rings again", symbol: "alarm")
        }
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          Text(gate.next.map { Clock.time($0) } ?? "Last ring")
            .font(.system(size: 50, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Palette.violetText)
          let left = gate.comebacks.filter { $0 > .now }.count
          Text(left == 1 ? "1 ring left" : "\(left) rings left").font(.subheadline).foregroundStyle(Palette.secondary)
        }
        .padding(.top, 10)
        Text("Until you type “\(gate.say)”.").font(.subheadline).foregroundStyle(Palette.ink).padding(.top, 6)
        Button {
          model.replying = gate.alarmID
        } label: {
          Label("Type it and end it", systemImage: "keyboard")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 14)
      }
      .card(border: Palette.violet, width: 2)
    } else if let morning = rangMorning {
      VStack(alignment: .leading, spacing: 0) {
        NavigationLink(value: Side.you) {
          HStack {
            Overline("You · this morning")
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.secondary)
          }
          .frame(minHeight: 28)
          .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.98))
        .accessibilityLabel("Your mornings")
        HStack(spacing: 12) {
          Text(Clock.time(morning.rangAt))
            .font(.system(size: 50, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
          Text("\(name) woke you.").font(.subheadline).foregroundStyle(Palette.secondary)
          Spacer(minLength: 0)
          Button {
            play(morning.voice)
          } label: {
            Image(systemName: "play.fill")
              .foregroundStyle(Palette.violetText)
              .frame(width: 44, height: 44)
              .background(Palette.ground, in: Circle())
          }
          .buttonStyle(Pressable(scale: 0.92))
          .accessibilityLabel("Hear \(name)'s message again")
        }
        .padding(.top, 10)
        Button {
          model.replying = morning.alarmID
        } label: {
          Label("Reply to \(name)", systemImage: "video.fill")
        }
        .buttonStyle(PillStyle())
        .padding(.top, 14)
      }
      .card(Palette.lavender, border: .clear)
    } else {
      NavigationLink(value: Side.you) {
        VStack(alignment: .leading, spacing: 0) {
          HStack {
            Overline("You · wake me between")
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.secondary)
          }
          if let next = state.me.nextMorning {
            RangeText(window: next.window, zone: state.me.timeZone).padding(.top, 10)
            HStack {
              Text(next.name).font(.subheadline).foregroundStyle(Palette.ink)
              Spacer()
              if let incoming = state.incoming, incoming.fireAt > .now {
                Tag(text: "\(name) set it", symbol: "lock.fill")
              } else {
                Tag(text: "Backup only", muted: true)
              }
            }
            .padding(.top, 12)
          } else {
            Text("Off").font(.system(size: 50, weight: .semibold, design: .rounded)).foregroundStyle(Palette.secondary.opacity(0.45)).padding(.top, 10)
            Text("Every day is off. Tap to turn one on.").font(.subheadline).foregroundStyle(Palette.secondary).padding(.top, 6)
          }
          Divider().overlay(Palette.border).padding(.top, 12)
          DayDots(days: state.me.days).padding(.top, 12)
        }
        .card()
      }
      .buttonStyle(Pressable(scale: 0.98))
      .accessibilityHint("Change when you wake up, day by day")
    }
  }

  // MARK: Their card

  @ViewBuilder
  private func theirCard(_ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    let zone = partner.timeZone
    let sent = state.sent.flatMap { $0.fireAt > .now ? $0 : nil }
    VStack(alignment: .leading, spacing: 0) {
      NavigationLink(value: Side.them) {
        VStack(alignment: .leading, spacing: 0) {
          HStack {
            Overline("\(name) · wakes between")
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.secondary)
          }
          if let next = partner.nextMorning {
            RangeText(window: next.window, zone: zone).padding(.top, 10)
            HStack(alignment: .center) {
              VStack(alignment: .leading, spacing: 1) {
                Text(next.name + (Clock.sameClock(as: zone) ? "" : ", their time")).font(.subheadline).foregroundStyle(Palette.ink)
                if !Clock.sameClock(as: zone) {
                  Text("\(Clock.time(next.start)) to \(Clock.time(next.end)) for you").font(.footnote).foregroundStyle(Palette.secondary)
                }
              }
              Spacer()
              if sent != nil { Tag(text: "Set", symbol: "checkmark") } else { Tag(text: "Not set", muted: true) }
            }
            .padding(.top, 12)
          } else {
            Text("\(name) has every day off.").font(.headline).foregroundStyle(Palette.ink).padding(.top, 10)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(Pressable(scale: 0.98))

      if let sent {
        VStack(alignment: .leading, spacing: 3) {
          Label("Rings at \(Clock.time(sent.fireAt, in: zone)) with your voice", systemImage: "play.fill")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.violetText)
          if let say = sent.say, !say.isEmpty {
            Text("Type it: “\(say)”").font(.footnote).foregroundStyle(Palette.secondary)
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
        .padding(.top, 12)
      } else if partner.nextMorning != nil {
        HStack(spacing: 10) {
          Button {
            recording = RecordRequest()
          } label: {
            Label("Record", systemImage: "mic.fill")
          }
          .buttonStyle(PillStyle())
          if !saved.all.isEmpty {
            Button("Saved · \(saved.all.count)") { path.append(.them) }
              .buttonStyle(PillStyle(prominent: false))
              .frame(maxWidth: 150)
          }
        }
        .padding(.top, 14)
      }
    }
    .card()
  }

  // MARK: One ask at a time, each with its reason

  @ViewBuilder
  private func askRow(_ state: PairState, _ partner: Person) -> some View {
    if alarmsBlocked(state) || model.gate != nil || rangMorning != nil {
      EmptyView()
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
          .frame(width: 52, height: 68)
          .clipShape(RoundedRectangle(cornerRadius: 12))
          .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 3) {
            Text("\(partner.name) woke up to you").font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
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
    } else {
      Text("\(partner.name)'s replies show up here.")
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
  @State private var confirmUnpair = false
  #if DEBUG
    @State private var debugNote: String?
  #endif
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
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
    }
  }
}
