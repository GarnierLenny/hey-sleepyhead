import AVFoundation
import SwiftUI

// Home leads with them: their face, their clock, where things stand in one sentence, one thing to do. Below, the
// mornings you've had together. Your own wake-up time is one quiet row.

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
  /// The first wake-up time, picked right on Home: nothing rings until it's saved.
  @State private var wake = Clock.date(forMinute: 420)
  @State private var savingWake = false
  /// First time only: "Do you need waking up?" answered Yes, so the wheel shows.
  @State private var needsWaking = false

  enum Side: Hashable { case you, them, mornings, saved }

  /// Where tomorrow's alarm stands, seen from this phone, most urgent first. Usually one of you is woken and the
  /// other records: the same alarm, from two sides.
  enum Now {
    case firstTime
    case alarmsOff
    case mission(Gate)
    case rang(AppModel.Morning)
    case theirFace(AlarmRef, ReplyRef)
    case waking(AlarmRef)
    case sent(AlarmRef)
    case reacted(ReplyRef)
    case youreUp(AppModel.Morning)
    case noTime
    case tonight(Clock.Morning)
    case sealed(AlarmRef, Clock.Morning)
    case waiting(Clock.Morning)
    case nobody
  }

  private func now(_ state: PairState, _ partner: Person) -> Now {
    if state.me.windowSet == false { return .firstTime }
    if alarmsBlocked(state) { return .alarmsOff }
    if let gate = model.gate { return .mission(gate) }
    if let morning = rangMorning { return .rang(morning) }
    if let sent = state.sent, sent.fireAt <= .now, sent.fireAt > .now.addingTimeInterval(-12 * 3600) {
      if let reply = model.replies.first(where: { $0.alarmId == sent.id && !$0.mine }) { return .theirFace(sent, reply) }
      return .waking(sent)
    }
    if let sent = state.sent, sent.fireAt > .now { return .sent(sent) }
    if let mine = model.replies.first(where: \.mine), mine.reaction != nil, mine.created > .now.addingTimeInterval(-12 * 3600) {
      return .reacted(mine)
    }
    if let morning = model.morning, model.hasReplied { return .youreUp(morning) }
    if partner.windowSet == false { return .noTime }
    if let next = partner.nextMorning { return .tonight(next) }
    if let mine = state.me.nextMorning {
      if let incoming = state.incoming, incoming.fireAt > .now { return .sealed(incoming, mine) }
      return .waiting(mine)
    }
    return .nobody
  }

  var body: some View {
    if let state = model.state, let partner = state.partner {
      let now = now(state, partner)
      NavigationStack(path: $path) {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            topBar(state)
            content(now, state, partner).transition(.step)
          }
          .padding(.horizontal, Space.gutter)
          .padding(.bottom, Space.s6)
          .animation(.settle, value: layoutKey(state))
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions(now, state, partner) }
        .background(Palette.surface)
        .refreshable { await model.refresh() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Side.self) { side in
          switch side {
          case .you: YouView(model: model)
          case .them: SamView(model: model, partner: partner) { open($0) }
          case .saved:
            SavedView(model: model, partner: partner) { alarm in
              path.removeLast()
              recording = RecordRequest(saved: alarm)
            }
          case .mornings: MorningsView(model: model, partner: partner) { open($0) }
          }
        }
      }
      .tint(Palette.violet)
      .sheet(item: $recording) { request in RecordSheet(model: model, partner: partner, saved: request.saved, startMinute: request.minute, focusSay: request.focusSay) }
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

  /// Everything that adds, removes or reshapes a block on Home.
  private func layoutKey(_ state: PairState) -> [Bool] {
    [
      alarmsBlocked(state), model.notifications == .notDetermined, model.morning != nil, model.hasReplied,
      state.sent != nil, state.incoming != nil, state.reply != nil, model.replies.isEmpty, model.gate != nil,
      state.sent?.doneAt != nil, state.me.windowSet == false, state.partner?.windowSet == false, needsWaking,
      model.replies.first(where: \.mine)?.reaction != nil,
    ]
  }

  /// Alarms are off and it matters: this phone has a morning to ring. The one who only records never sees it.
  private func alarmsBlocked(_ state: PairState) -> Bool {
    model.alarms != .authorized && (state.me.nextMorning != nil || state.incoming != nil)
  }

  private var rangMorning: AppModel.Morning? { model.hasReplied ? nil : model.morning }

  // MARK: The top: your streak, the gear

  private func topBar(_ state: PairState) -> some View {
    let streak = Streak.count(model.replies.map(\.created))
    return HStack {
      if streak >= 2 {
        HStack(spacing: Space.s1) {
          Image(systemName: "flame.fill").foregroundStyle(Palette.yolk)
          Text("\(streak)").monospacedDigit()
        }
        .font(.bodyStrong)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, Space.s3)
        .frame(height: 40)
        .overlay(Capsule().strokeBorder(Palette.line, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) mornings in a row")
      }
      Spacer()
      Button {
        showSettings = true
      } label: {
        Image(systemName: "gearshape").font(.system(size: 22, weight: .semibold)).frame(width: 44, height: 44)
      }
      .buttonStyle(Pressable())
      .foregroundStyle(Palette.inkMuted)
      .accessibilityLabel("Settings")
    }
    .frame(height: 44)
  }

  // MARK: Where things stand

  @ViewBuilder
  private func content(_ now: Now, _ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    let zone = partner.timeZone
    switch now {
    case .firstTime:
      if needsWaking {
        header(lead: "\(name) picks how you wake up. Nothing rings until you save it.") { Words("When do you need to be up?") }
        DatePicker("Wake-up time", selection: $wake, displayedComponents: .hourAndMinute)
          .datePickerStyle(.wheel)
          .labelsHidden()
          .frame(maxWidth: .infinity)
          .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Radius.lg))
          .sensoryFeedback(.tick, trigger: Clock.minute(of: wake))
          .padding(.top, Space.s6)
        if let error = model.error { ErrorLine(error) }
      } else {
        header(lead: "\(name) answers for themselves. You can change it any day.") { Words("Do you need waking up?") }
        VStack(spacing: Space.s4) {
          choice("alarm.fill", tile: Palette.violet, "Yes, \(name) wakes me", "Next, pick your time") { needsWaking = true }
          choice("mic.fill", tile: Palette.surfaceSunken, "No, I wake \(name)", "You record their alarm") {
            Task { await model.setSchedule(Array(repeating: nil, count: 7)) }
          }
        }
        .padding(.top, Space.s8)
      }

    case .alarmsOff:
      if let mine = state.me.nextMorning {
        header(lead: nil) { face(partner); Words("wakes you at \(Clock.time(mine.end))") }
      } else {
        header(lead: nil) { Words("Alarms are off") }
      }
      AlarmsOffCard(model: model, partner: name).padding(.top, Space.s6)

    case .mission(let gate):
      header {
        face(partner)
        Words(gate.isDare ? "dares you" : "says type this")
      } lead: {
        if let next = gate.next {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            homeLead("It rings again in \(Countdown.clock(max(0, Int(next.timeIntervalSince(context.date))))) if you don't.")
          }
        } else {
          homeLead("Then the alarm is over for good.")
        }
      }
      missionCard(
        dare: gate.isDare, say: gate.say, mine: true,
        detail: gate.isDare ? "8 seconds on camera. You choose if \(name) sees it." : "Filmed while you type. You choose if \(name) sees it.")
      Track(step: 2, labels: ["Recorded", "Rang", "Woke up"]).padding(.top, Space.s8)

    case .rang(let morning):
      header(lead: "Say good morning back. Only \(name) sees it.") { face(partner); Words("woke you at \(Clock.time(morning.rangAt))") }
      Button {
        play(morning.voice)
      } label: {
        HStack(spacing: Space.s4) {
          iconTile(playing == morning.voice ? "waveform" : "play.fill", fill: Palette.sunrise, ink: Palette.onSunrise)
          VStack(alignment: .leading, spacing: 2) {
            Text("Hear it again").font(.bodyStrong)
            Text("\(name)'s voice").font(.detail).foregroundStyle(Palette.inkMuted)
          }
        }
        .padding(Space.s4)
      }
      .buttonStyle(LipCardStyle())
      .padding(.top, Space.s6)
      mornings(big: true)

    case .theirFace(let sent, let reply):
      header(lead: "\(Clock.time(reply.created)). Here's their face.") {
        face(partner)
        Words(sent.dare == true ? "did your dare" : sent.say?.isEmpty == false ? "typed it" : "is up")
      }
      Button {
        open(reply)
      } label: {
        Group {
          if let image = model.thumbnails[reply.id] {
            Image(uiImage: image).resizable().scaledToFill()
          } else {
            CameraStandIn.room
          }
        }
        .frame(height: 160)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay { Image(systemName: "play.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(.white).shadow(radius: 4) }
      }
      .buttonStyle(Pressable())
      .accessibilityLabel("Watch \(name)'s morning")
      .padding(.top, Space.s6)
      .task { _ = await model.thumbnail(for: reply) }
      ReactRow(model: model, reply: reply, name: name).padding(.top, Space.s8)

    case .reacted(let reply):
      header(lead: "It's on your clip in Mornings.") {
        face(partner)
        Words("reacted to your \(reply.dare == true ? "dare" : "morning")")
      }
      ReactionCard(emoji: reply.reaction ?? "", from: name, dare: reply.dare == true).padding(.top, Space.s6)
      mornings(big: true, top: Space.s8)

    case .waking(let sent):
      header(lead: "Their alarm rang at \(Clock.time(sent.fireAt, in: zone)). Their face lands here when they're up.") {
        face(partner)
        Words("is waking up")
      }
      Track(step: 2, labels: ["Recorded", "Rang", "Woke up"]).padding(.top, Space.s6)
      mornings(big: true)

    case .sent(let sent):
      let voice = model.sentVoice
      let sound = model.sentSound
      header {
        Words("\(name) wakes up to")
        if let voice {
          let url = SavedAlarms.shared.url(of: voice)
          Button { play(url) } label: { VoiceChip(duration: voice.duration, playing: playing == url) }.buttonStyle(Pressable())
        } else if let sound {
          soundChip(sound, big: true)
        }
      } lead: {
        TimelineView(.periodic(from: .now, by: 1)) { context in
          let left = max(0, Int(sent.fireAt.timeIntervalSince(context.date)))
          // A countdown reads well under a day; past that, the day says it better.
          homeLead(
            left < 86_400
              ? "Rings in \(Countdown.clock(left)). Sealed until then."
              : "Rings \(sent.fireAt.formatted(.dateTime.weekday(.wide))) at \(Clock.time(sent.fireAt, in: zone)). Sealed until then.")
        }
      }
      if let say = sent.say, !say.isEmpty {
        missionCard(
          dare: sent.dare == true, say: say, mine: false, sound: voice != nil ? sound : nil,
          detail: sent.dare == true ? "8 seconds on camera. You get the clip." : "Until they do, it rings every 3 minutes.")
      } else if voice != nil, let sound {
        overCard(sound)
      }
      Track(step: 1, labels: ["Recorded", "Rings \(Clock.time(sent.fireAt, in: zone))", "Woke up"]).padding(.top, Space.s8)
      mornings(big: false)

    case .youreUp:
      header(lead: "Have a good day.") { face(partner); Words("got your face") }
      mornings(big: true, top: Space.s8)

    case .noTime:
      header(
        lead: model.notifications == .notDetermined
          ? "Turn on notifications to hear the moment they do." : "You'll get a notification when they do."
      ) {
        face(partner)
        Words("hasn't picked a time")
      }
      Track(step: -1, labels: ["Recorded", "Rings", "Woke up"]).padding(.top, Space.s6)
      mornings(big: false)

    case .tonight(let next):
      header(lead: "Your voice is the first thing they hear \(dayWord(next)).") {
        Words("Wake")
        face(partner)
        Words("up at")
        Text(Clock.time(next.end, in: zone)).font(SentenceStyle.words).foregroundStyle(Palette.violetText).monospacedDigit()
      }
      HStack(spacing: Space.s3) {
        makeTile("mic.fill", "Your voice", "And a sound, if you like") { recording = RecordRequest() }
        makeTile("keyboard", "Their mission", "Type it, or a dare") { recording = RecordRequest(focusSay: true) }
      }
      .padding(.top, Space.s6)
      if let incoming = state.incoming, incoming.fireAt > .now, let mine = state.me.nextMorning {
        sealedRow(mine).padding(.top, Space.s6)
      }
      mornings(big: false)

    case .sealed(let incoming, let mine):
      header(lead: "What you'll hear is a secret. Sleep well.") { face(partner); Words("wakes you at \(Clock.time(mine.end))") }
      HStack(spacing: Space.s4) {
        Image(systemName: "lock.fill")
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(Palette.onViolet)
          .frame(width: 48, height: 48)
          .background(Palette.violet, in: RoundedRectangle(cornerRadius: Radius.sm))
        VStack(alignment: .leading, spacing: 2) {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Countdown.clock(max(0, Int(incoming.fireAt.timeIntervalSince(context.date)))))
              .font(.display)
              .monospacedDigit()
              .contentTransition(.numericText(countsDown: true))
          }
          Text("until you find out").font(.detail)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(Palette.onNight)
      .padding(Space.s6)
      .background(Palette.night, in: RoundedRectangle(cornerRadius: Radius.lg))
      .padding(.top, Space.s6)
      Track(step: 1, labels: ["Recorded", "Rings \(Clock.time(mine.end))", "Woke up"]).padding(.top, Space.s8)
      mornings(big: true)

    case .waiting(let mine):
      header(lead: "They haven't recorded it yet. If they don't, a normal tone rings.") {
        face(partner)
        Words("wakes you at")
        Button { path.append(.you) } label: {
          Chip(ink: Palette.ink) { Text(Clock.time(mine.end)).monospacedDigit() }
        }
        .buttonStyle(Pressable())
        .accessibilityHint("Change your wake-up time")
      }
      Track(step: 0, labels: ["Recorded", "Rings \(Clock.time(mine.end))", "Woke up"]).padding(.top, Space.s6)
      mornings(big: true)

    case .nobody:
      header(lead: "Nobody needs waking. Sleep in.") { Words("No alarm tomorrow") }
      mornings(big: true, top: Space.s8)
    }
  }

  // MARK: The one thing to do, where the thumb is

  @ViewBuilder
  private func actions(_ now: Now, _ state: PairState, _ partner: Person) -> some View {
    let name = partner.name
    let buttons = VStack(spacing: Space.s2) {
      switch now {
      case .firstTime:
        if needsWaking {
          Button(savingWake ? "Saving…" : "Save") {
            savingWake = true
            Task {
              let minute = Clock.minute(of: wake)
              await model.setWindow(Window(start: minute, end: minute))
              savingWake = false
            }
          }
          .buttonStyle(LipButtonStyle())
          .disabled(savingWake)
          Text("You can change it any day.").font(.detail).foregroundStyle(Palette.inkMuted)
        }
      case .mission(let gate):
        Button {
          model.replying = gate.alarmID
        } label: {
          Label(gate.isDare ? "Do the dare" : "Type it", systemImage: gate.isDare ? "video.fill" : "keyboard")
        }
        .buttonStyle(LipButtonStyle(kind: .sunrise))
      case .rang(let morning):
        Button {
          model.replying = morning.alarmID
        } label: {
          Label("Reply to \(name)", systemImage: "video.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .sunrise))
      case .theirFace(_, let reply):
        Button {
          open(reply)
        } label: {
          Label("Watch it", systemImage: "play.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .sunrise))
      case .sent(let sent):
        Button("Record a new one") {
          recording = RecordRequest(saved: model.sentVoice, minute: Clock.minuteOfDay(sent.fireAt, in: partner.timeZone))
        }
        .buttonStyle(LipButtonStyle(kind: .ghost))
      case .youreUp(let morning):
        Button {
          play(morning.voice)
        } label: {
          Label("Hear \(name) again", systemImage: playing == morning.voice ? "waveform" : "play.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .secondary))
      case .noTime:
        if model.notifications == .notDetermined {
          Button {
            Task { await model.askNotifications() }
          } label: {
            Label("Turn on notifications", systemImage: "bell.fill")
          }
          .buttonStyle(LipButtonStyle())
        }
      case .tonight:
        Button {
          recording = RecordRequest()
        } label: {
          Label("Record \(name)'s alarm", systemImage: "mic.fill")
        }
        .buttonStyle(LipButtonStyle())
        if !saved.all.isEmpty {
          Button("Send a saved one · \(saved.all.count)") { path.append(.saved) }.buttonStyle(LipButtonStyle(kind: .ghost))
        }
      case .reacted(let reply):
        Button {
          open(reply)
        } label: {
          Label("Watch your \(reply.dare == true ? "dare" : "clip")", systemImage: "play.fill")
        }
        .buttonStyle(LipButtonStyle(kind: .secondary))
      case .alarmsOff, .waking, .sealed, .waiting, .nobody:
        EmptyView()
      }
    }
    buttons
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s3)
      .padding(.bottom, Space.s2)
      .background(Palette.surface)
  }

  // MARK: Pieces

  /// The sentence that says where things stand, and the line under it.
  private func header<W: View, L: View>(@ViewBuilder _ words: () -> W, @ViewBuilder lead: () -> L) -> some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      HomeSentence { words() }
      lead()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, Space.s8)
  }

  private func header<W: View>(lead: String?, @ViewBuilder _ words: () -> W) -> some View {
    header(words) { if let lead { homeLead(lead) } }
  }

  private func homeLead(_ text: String) -> some View {
    Text(text).font(.bodyText).foregroundStyle(Palette.inkMuted).fixedSize(horizontal: false, vertical: true)
  }

  /// Their face and name, a word of the sentence: it opens their side.
  private func face(_ partner: Person) -> some View {
    Button { path.append(.them) } label: { FaceChip(name: partner.name, image: model.replyThumbnail) }
      .buttonStyle(Pressable())
      .accessibilityHint("Opens \(partner.name)'s side")
  }

  private func dayWord(_ next: Clock.Morning) -> String {
    next.name == "Today" || next.name == "Tomorrow" ? next.name.lowercased() : "on \(next.name)"
  }

  private func iconTile(_ symbol: String, fill: Color, ink: Color) -> some View {
    Image(systemName: symbol)
      .font(.system(size: 20, weight: .bold))
      .foregroundStyle(ink)
      .frame(width: 48, height: 48)
      .background(fill, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
  }

  private func choice(_ symbol: String, tile: Color, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: Space.s4) {
        iconTile(symbol, fill: tile, ink: tile == Palette.violet ? Palette.onViolet : Palette.violetText)
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.bodyStrong)
          Text(detail).font(.detail).foregroundStyle(Palette.inkMuted)
        }
      }
      .padding(Space.s4)
    }
    .buttonStyle(LipCardStyle())
  }

  /// "Your voice" and "Their mission": what you'll make tonight, each opening its part of the night.
  private func makeTile(_ symbol: String, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: Space.s3) {
        Image(systemName: symbol)
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(Palette.violetText)
          .frame(width: 40, height: 40)
          .background(Palette.violetSoft, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.bodyStrong)
          Text(detail).font(.detail).foregroundStyle(Palette.inkMuted).fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(Space.s4)
      .frame(maxHeight: .infinity, alignment: .topLeading)
    }
    .buttonStyle(LipCardStyle())
  }

  /// A sound, as a word you can press to hear it.
  private func soundChip(_ sound: AlarmSound, big: Bool) -> some View {
    Button {
      if let url = sound.url { play(url) }
    } label: {
      if big {
        Chip(ink: Palette.violetText) { Text("\(sound.emoji) \(sound.name)") }
      } else {
        Text("\(sound.emoji) \(sound.name)")
          .font(.bodyStrong)
          .padding(.horizontal, Space.s4)
          .frame(height: 40)
          .lipped(
            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous), fill: Palette.surface, stroke: Palette.lineControl,
            lip: Palette.lineControl)
          .foregroundStyle(Palette.ink)
      }
    }
    .buttonStyle(Pressable())
    .accessibilityLabel("The \(sound.name) sound. Plays it.")
  }

  private func overRow(_ sound: AlarmSound) -> some View {
    HStack(spacing: Space.s3) {
      Eyebrow("Over", color: Palette.sunriseText)
      soundChip(sound, big: false)
    }
  }

  private func overCard(_ sound: AlarmSound) -> some View {
    overRow(sound)
      .padding(Space.s6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.sunriseSoft, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
      .padding(.top, Space.s6)
  }

  /// What stops the alarm, on the morning's warm colour: the sentence they type, or the dare.
  private func missionCard(dare: Bool, say: String, mine: Bool, sound: AlarmSound? = nil, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if let sound { overRow(sound).padding(.bottom, Space.s4) }
      HStack(spacing: 6) {
        Image(systemName: dare ? "video.fill" : "keyboard").font(.system(size: 13, weight: .bold))
        Text((dare ? "Dare" : mine ? "Type it" : "They type").uppercased()).font(.label).tracking(0.6)
      }
      .foregroundStyle(Palette.sunriseText)
      Text(say).font(.titleText).foregroundStyle(Palette.ink).padding(.top, Space.s1).fixedSize(horizontal: false, vertical: true)
      Text(detail).font(.detail).foregroundStyle(Palette.inkMuted).padding(.top, Space.s2).fixedSize(horizontal: false, vertical: true)
    }
    .padding(Space.s6)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.sunriseSoft, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    .padding(.top, Space.s6)
  }

  /// Both of you wake tomorrow: yours, sealed, one line under theirs.
  private func sealedRow(_ mine: Clock.Morning) -> some View {
    HStack(spacing: Space.s4) {
      Image(systemName: "lock.fill")
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(Palette.onNight)
        .frame(width: 40, height: 40)
        .background(Palette.night, in: Circle())
      VStack(alignment: .leading, spacing: 2) {
        Text("Your alarm").font(.bodyStrong)
        Text("Set for you. It's a secret.").font(.detail).foregroundStyle(Palette.inkMuted)
      }
      Spacer(minLength: 0)
      Text(Clock.time(mine.end)).font(.titleText).monospacedDigit()
    }
    .padding(.horizontal, Space.s5)
    .padding(.vertical, Space.s4)
    .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Palette.line, lineWidth: 2))
  }

  // MARK: The mornings together

  @ViewBuilder
  private func mornings(big: Bool, top: CGFloat = Space.s10) -> some View {
    let partner = model.state?.partner
    if !model.replies.isEmpty, let partner {
      VStack(alignment: .leading, spacing: Space.s3) {
        HStack(alignment: .firstTextBaseline) {
          Text("Mornings").font(.titleText).foregroundStyle(Palette.ink)
          Spacer()
          Button("See all") { path.append(.mornings) }.buttonStyle(QuietStyle())
        }
        ScrollView(.horizontal) {
          HStack(spacing: Space.s3) {
            ForEach(model.replies.prefix(10)) { reply in
              Button {
                open(reply)
              } label: {
                MorningTile(model: model, reply: reply, name: partner.name, zone: partner.timeZone, width: big ? 104 : 76, labeled: false)
              }
              .buttonStyle(Pressable())
            }
          }
          .padding(.horizontal, Space.gutter)
          .padding(.bottom, Space.s3)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.gutter)
      }
      .padding(.top, top)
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

/// Mornings in a row with a face in them, counting back from today (or from yesterday, before today's lands).
enum Streak {
  static func count(_ dates: [Date], now: Date = .now, calendar: Calendar = .current) -> Int {
    let days = Set(dates.map { calendar.startOfDay(for: $0) })
    var day = calendar.startOfDay(for: now)
    if !days.contains(day) { day = calendar.date(byAdding: .day, value: -1, to: day) ?? day }
    var count = 0
    while days.contains(day) {
      count += 1
      guard let before = calendar.date(byAdding: .day, value: -1, to: day) else { break }
      day = before
    }
    return count
  }

  static func check() {
    let cal = Calendar(identifier: .gregorian)
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9))!
    let day = { (back: Int) in cal.date(byAdding: .day, value: -back, to: now)! }
    assert(count([], now: now, calendar: cal) == 0)
    assert(count([day(0), day(1), day(2)], now: now, calendar: cal) == 3)
    assert(count([day(1), day(2)], now: now, calendar: cal) == 2)  // today's not in yet
    assert(count([day(0), day(2)], now: now, calendar: cal) == 1)  // a gap ends it
    assert(count([day(0), day(0), day(1)], now: now, calendar: cal) == 2)  // two faces, one morning
  }
}

// MARK: Home's pieces


struct Caption: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(.footnote).foregroundStyle(Palette.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12)
  }
}

/// Alarms are off while this phone is counted on to ring: said loudly, with the way out. The one dark card.
struct AlarmsOffCard: View {
  let model: AppModel
  var partner: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s5) {
      HStack(alignment: .top, spacing: Space.s4) {
        Image(systemName: "bell.slash.fill")
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(Palette.onAlarm)
          .frame(width: 48, height: 48)
          .background(Palette.alarm, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Space.s1) {
          Text("Alarms are off").font(.titleText)
          Text(partner.map { "Nothing rings tomorrow, not \($0)'s voice and not your backup." } ?? "Nothing rings tomorrow, not even your backup.")
            .font(.detail)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .foregroundStyle(Palette.onNight)
      Button(model.alarms == .notDetermined ? "Allow alarms" : "Open Settings") {
        if model.alarms == .notDetermined { Task { await model.askAlarms() } } else { AppModel.openSettings() }
      }
      .buttonStyle(LipButtonStyle(kind: .secondary))
    }
    .padding(Space.s6)
    .background(Palette.night, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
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
          .animation(.quick, value: left)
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
