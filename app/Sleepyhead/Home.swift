import AVFoundation
import SwiftUI

// Home leads with them: their face, their clock, where things stand in one sentence, one thing to do. Below, the
// mornings you've had together. Your own wake-up time is one quiet row.

struct Clip: Identifiable {
  let url: URL
  var created: Date?
  /// My own reply, not theirs.
  var mine = false
  /// The morning it is, for its words and the signed copy.
  var reply: ReplyRef?
  var id: URL { url }
}

struct HomeView: View {
  let model: AppModel
  @State private var path: [Side] = []
  @State private var recording: RecordRequest?
  @State private var showSettings = false
  @State private var clip: Clip?
  /// The reaction to your last morning that you've watched ("replyId|emoji"): it's news once, then Home moves on.
  @AppStorage("seenReaction") private var seenReaction = ""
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
    case youreUp(AppModel.Morning)
    case noTime
    case tonight(Clock.Morning)
    case sealed(AlarmRef, Clock.Morning)
    case waiting(Clock.Morning)
    case nobody
  }

  /// Their reaction to your last morning, until you watch it (12 hours at most): news, shown as a card under the band
  /// while Home goes on saying where things stand.
  private var newReaction: ReplyRef? {
    guard let mine = model.replies.first(where: \.mine), let reaction = mine.reaction,
      mine.created > .now.addingTimeInterval(-12 * 3600), seenReaction != "\(mine.id)|\(reaction)"
    else { return nil }
    return mine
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
    // You only record: their countdown. When you both wake, night waits for both alarms (below).
    let sentPending = state.sent.map { $0.fireAt > .now } ?? false
    if let sent = state.sent, sentPending, state.me.nextMorning == nil { return .sent(sent) }
    if let morning = model.morning, model.hasReplied { return .youreUp(morning) }
    if partner.windowSet == false { return .noTime }
    if let next = partner.nextMorning, !sentPending { return .tonight(next) }
    if let mine = state.me.nextMorning {
      if let incoming = state.incoming, incoming.fireAt > .now { return .sealed(incoming, mine) }
      return .waiting(mine)
    }
    return .nobody
  }

  var body: some View {
    if let state = model.state, let partner = state.partner {
      let now = now(state, partner)
      let nightTop = switch now { case .sent, .sealed: true; default: false }
      let dayTop = switch now { case .tonight, .waiting: true; default: false }
      NavigationStack(path: $path) {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            // Their reaction, while it's news: next to your face, not over a mission or a ring (those come first).
            let news = urgent(now) ? nil : newReaction
            let note = bandNote(now, state, partner)
            switch now {
            case .sent(let sent):
              nightBand(rings: sent.fireAt, whose: "\(partner.name)'s", at: Clock.time(sent.fireAt, in: partner.timeZone), state, news: news)
            case .sealed(let incoming, _):
              nightBand(rings: incoming.fireAt, whose: "Your", at: Clock.time(incoming.fireAt), state, news: news, note: note)
            case .tonight(let next):
              dayBand(whose: partner.name, day: next.name, state, news: news, note: note)
            case .waiting(let mine):
              dayBand(whose: "You", day: mine.name, state, news: news, note: note)
            default:
              topBar(state, news: news)
            }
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
        // White status bar over the night band, dark over the day's light sky (in both themes).
        .toolbarColorScheme(nightTop ? .dark : dayTop ? .light : nil, for: .navigationBar)
        .navigationDestination(for: Side.self) { side in
          switch side {
          case .you: YouView(model: model)
          case .them: SamView(model: model, partner: partner) { open($0) }
          case .saved:
            SavedView(model: model, partner: partner) { alarm in
              path.removeLast()
              recording = RecordRequest(saved: alarm)
            }
          case .mornings: MorningsView(model: model, partner: partner)
          }
        }
      }
      .tint(Palette.violet)
      .sheet(item: $recording) { request in
        RecordSheet(model: model, partner: partner, saved: request.saved, startMinute: request.minute, focusSay: request.focusSay, startSound: request.sound)
      }
      .sheet(isPresented: $showSettings) { SettingsSheet(model: model) }
      .fullScreenCover(item: $clip, onDismiss: startRecordingIfAsked) { clip in
        // The full morning (its words, its keystrokes): the newest one arrives as a short summary.
        ClipView(url: clip.url, partner: partner, repliedAt: clip.created, mine: clip.mine,
                 reply: clip.reply.map { brief in model.replies.first { $0.id == brief.id } ?? brief }) {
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
    if reply.mine, let reaction = reply.reaction { seenReaction = "\(reply.id)|\(reaction)" }
    Task {
      if let url = try? await model.downloadReply(reply) { clip = Clip(url: url, created: reply.created, mine: reply.mine, reply: reply) }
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
      newReaction != nil,
    ]
  }

  /// Something to do right now: nothing else sits above it.
  private func urgent(_ now: Now) -> Bool {
    switch now {
    case .firstTime, .mission, .rang: true
    default: false
    }
  }

  /// Alarms are off and it matters: this phone has a morning to ring. The one who only records never sees it.
  private func alarmsBlocked(_ state: PairState) -> Bool {
    model.alarms != .authorized && (state.me.nextMorning != nil || state.incoming != nil)
  }

  private var rangMorning: AppModel.Morning? { model.hasReplied ? nil : model.morning }

  // MARK: The top: your streak, your face (Settings)

  /// Your streak, their reaction while it's news (`news`), and your face (Settings).
  private func topBar(_ state: PairState, news: ReplyRef? = nil, onNight: Bool = false, onDay: Bool = false) -> some View {
    let streak = Streak.count(model.replies.map(\.created))
    return HStack {
      if streak >= 2 {
        HStack(spacing: Space.s1) {
          Image(systemName: "flame.fill").foregroundStyle(Palette.yolk)
          Text("\(streak)").monospacedDigit()
        }
        .font(.bodyStrong)
        .foregroundStyle(onNight ? .white : onDay ? DaySky.ink : Palette.ink)
        .padding(.horizontal, Space.s3)
        .frame(height: 40)
        .background(onNight ? Color.white.opacity(0.14) : onDay ? Color.white.opacity(0.6) : .clear, in: Capsule())
        .overlay(Capsule().strokeBorder(onNight || onDay ? .clear : Palette.line, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) mornings in a row")
      }
      Spacer()
      if let news, let emoji = news.reaction {
        // The reaction is the message: its emoji, a dot while it's new. Opens your clip, where it sits as a sticker.
        Button { open(news) } label: {
          Text(emoji)
            .font(.system(size: 22))
            .frame(width: 40, height: 40)
            .background(onNight ? Color.white.opacity(0.14) : onDay ? Color.white.opacity(0.6) : .clear, in: Circle())
            .overlay(Circle().strokeBorder(onNight || onDay ? .clear : Palette.line, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
              Circle().fill(Palette.violet).frame(width: 10, height: 10).padding(2).background(.white, in: Circle()).offset(x: 2, y: -2)
            }
            .pop()
            .frame(width: 44, height: 44)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(
          "\(state.partner?.name ?? "They") reacted \(Reaction.name(emoji)) to your \(news.dare == true ? "dare" : "morning")")
        .accessibilityHint("Watch your clip")
        .transition(.scale(scale: 0.9).combined(with: .opacity))
      }
      Button {
        showSettings = true
      } label: {
        Avatar(name: state.me.name, face: model.myFace, size: 36)
          .overlay(Circle().strokeBorder(onNight ? Color.white.opacity(0.9) : onDay ? .white : Palette.line, lineWidth: 2))
          .frame(width: 44, height: 44)
      }
      .buttonStyle(Pressable())
      .accessibilityLabel("You, and Settings")
    }
    .frame(height: 44)
  }

  /// You sent tonight's: the top turns to night, the countdown to their alarm and where it stands in it.
  /// Night over Home once an alarm is sealed for tonight, on either side: `whose` alarm, when it `rings`, `at` what time.
  private func nightBand(rings: Date, whose: String, at time: String, _ state: PairState, news: ReplyRef?, note: BandNote? = nil) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      topBar(state, news: news, onNight: true)
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let left = max(0, Int(rings.timeIntervalSince(context.date)))
        // Under a day, a countdown; past that, the day says it better.
        VStack(alignment: .leading, spacing: 0) {
          Text(left < 86_400 ? "\(whose) alarm rings in" : "\(whose) alarm rings")
            .font(.label)
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.white.opacity(0.72))
          Text(left < 86_400 ? Countdown.clock(left) : rings.formatted(.dateTime.weekday(.wide)))
            .font(.system(size: 56, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
      }
      .padding(.top, Space.s4)
      notePill(note, onNight: true)
      Track(step: 1, labels: ["Recorded", "Rings \(time)", "Woke up"], onNight: true)
        .padding(.top, Space.s5)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s2)
    .padding(.bottom, Space.s5)
    // Edge to edge and up under the status bar, round at the bottom only; night above it too, for the pull to refresh.
    .background {
      NightSky()
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
        .background(alignment: .top) { Palette.night.frame(height: 600).offset(y: -560) }
        .ignoresSafeArea(edges: .top)
    }
    .padding(.horizontal, -Space.gutter)
  }

  /// When you both wake, the other alarm, as a pill under the band's big line (the rest of Home is the one-way screen).
  private struct BandNote {
    let icon: String
    let text: String
    var action: (() -> Void)? = nil
  }

  private func bandNote(_ now: Now, _ state: PairState, _ partner: Person) -> BandNote? {
    guard partner.nextMorning != nil, let mine = state.me.nextMorning else { return nil }
    switch now {
    case .tonight:
      // Theirs is the one missing: where yours is.
      return state.incoming.map { $0.fireAt > .now } == true
        ? BandNote(icon: "lock.fill", text: "Your alarm is set · \(Clock.time(mine.end))")
        : BandNote(icon: "circle.dashed", text: "Yours isn't recorded yet")
    case .waiting, .sealed:
      // Yours is in focus: theirs is sent. A tap changes it, like Change it.
      guard let sent = state.sent, sent.fireAt > .now else { return nil }
      return BandNote(icon: "checkmark", text: "\(partner.name)'s alarm is sent · \(Clock.time(sent.fireAt, in: partner.timeZone))") {
        recording = RecordRequest(saved: model.sentVoice, minute: Clock.minuteOfDay(sent.fireAt, in: partner.timeZone), sound: model.sentSound)
      }
    default:
      return nil
    }
  }

  @ViewBuilder private func notePill(_ note: BandNote?, onNight: Bool) -> some View {
    if let note {
      let pill = HStack(spacing: 6) {
        Image(systemName: note.icon).font(.system(size: 12, weight: .heavy))
        Text(note.text).lineLimit(1).minimumScaleFactor(0.8)
      }
      .font(.system(size: 15, weight: .heavy, design: .rounded))
      .padding(.horizontal, Space.s3)
      .frame(height: 32)
      .background(onNight ? Color.white.opacity(0.14) : Color.white.opacity(0.6), in: Capsule())
      .padding(.top, Space.s3)
      if let action = note.action {
        Button(action: action) { pill }.buttonStyle(Pressable()).accessibilityHint("Change it")
      } else {
        pill
      }
    }
  }

  /// No alarm set yet for the next morning: the day sky, and it says so. No time and no track, so it never looks set.
  /// `whose`: their name (you record it) or "You" (you're woken). `day`: "Tomorrow", "Today" or the weekday.
  private func dayBand(whose: String, day: String, _ state: PairState, news: ReplyRef?, note: BandNote?) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      topBar(state, news: news, onDay: true)
      VStack(alignment: .leading, spacing: 2) {
        Text("\(whose), \(day)")
          .font(.label)
          .textCase(.uppercase)
          .tracking(0.6)
          .foregroundStyle(DaySky.ink.opacity(0.72))
        Text("No alarm yet")
          .font(.system(size: 44, weight: .heavy, design: .rounded))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .accessibilityAddTraits(.isHeader)
        notePill(note, onNight: false)
      }
      .padding(.top, Space.s4)
    }
    .foregroundStyle(DaySky.ink)
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s2)
    .padding(.bottom, Space.s6)
    // Like the night band: edge to edge, under the status bar, round at the bottom; sky above it for the pull to refresh.
    .background {
      DaySky()
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
        .background(alignment: .top) { DaySky.top.frame(height: 600).offset(y: -560) }
        .ignoresSafeArea(edges: .top)
    }
    .padding(.horizontal, -Space.gutter)
  }

  /// What's to come, not there yet: a dashed outline and a faded emoji. Once sent, it's a sealed tile.
  private func emptyTile(_ emoji: String, _ title: String, _ status: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(emoji)
        .font(.system(size: 26))
        .grayscale(1)
        .opacity(0.4)
        .frame(width: 48, height: 48)
        .background(Palette.surfaceSunken, in: Circle())
      Text(title).font(.bodyStrong).foregroundStyle(Palette.inkMuted).lineLimit(1).minimumScaleFactor(0.8).padding(.top, Space.s3)
      Text(status).font(.note).foregroundStyle(Palette.inkFaint).padding(.top, 2)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Space.s4)
    .overlay(
      RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        .strokeBorder(Palette.lineControl, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title): \(status.lowercased())")
  }

  /// Something waiting for you tonight that you can't see yet: you know it's there, not what. Its emoji blurred under a lock.
  private func sealedTile(_ emoji: String, _ title: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(emoji)
        .font(.system(size: 26))
        .blur(radius: 3)
        .opacity(0.85)
        .frame(width: 48, height: 48)
        .background(Palette.surface, in: Circle())
        .overlay(alignment: .bottomTrailing) {
          Image(systemName: "lock.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Palette.onViolet)
            .frame(width: 22, height: 22)
            .background(Palette.violet, in: Circle())
            .overlay(Circle().strokeBorder(Palette.violetSoft, lineWidth: 2))
            .offset(x: 4, y: 4)
        }
      Text(title).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.8).padding(.top, Space.s3)
      Text("Sealed until it rings").font(.note).foregroundStyle(Palette.inkMuted).padding(.top, 2)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Space.s4)
    .lipped(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous), fill: Palette.violetSoft, stroke: Palette.lineControl, lip: Palette.lineControl)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title), sealed until it rings")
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
          iconTile(playing == morning.voice ? "stop.fill" : "play.fill", fill: Palette.sunrise, ink: Palette.onSunrise)
          VStack(alignment: .leading, spacing: 2) {
            Text("Hear it again").font(.bodyStrong)
            Text("\(name)'s voice").font(.detail).foregroundStyle(Palette.inkMuted)
          }
        }
        .padding(Space.s4)
      }
      .buttonStyle(LipCardStyle())
      .padding(.top, Space.s6)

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

    case .waking(let sent):
      header(lead: "Their alarm rang at \(Clock.time(sent.fireAt, in: zone)). Their face lands here when they're up.") {
        face(partner)
        Words("is waking up")
      }
      Track(step: 2, labels: ["Recorded", "Rang", "Woke up"]).padding(.top, Space.s6)

    case .sent(let sent):
      let voice = model.sentVoice
      let sound = model.sentSound
      header(lead: nil) {
        face(partner)
        Words("wakes up to")
        if let voice {
          let url = SavedAlarms.shared.url(of: voice)
          Button { play(url) } label: { VoiceChip(duration: voice.duration, playing: playing == url) }.buttonStyle(Pressable())
        } else if let sound {
          soundChip(sound, big: true)
        }
      }
      if let say = sent.say, !say.isEmpty {
        missionCard(
          dare: sent.dare == true, say: say, mine: false, sound: voice != nil ? sound : nil,
          detail: sent.dare == true ? "8 seconds on camera. You get the clip." : "Until they do, it rings every 3 minutes.")
      } else if voice != nil, let sound {
        overCard(sound)
      }

    case .youreUp:
      header(lead: "Have a good day.") { face(partner); Words("got your face") }

    case .noTime:
      header(
        lead: model.notifications == .notDetermined
          ? "Turn on notifications to hear the moment they do." : "You'll get a notification when they do."
      ) {
        face(partner)
        Words("hasn't picked a time")
      }
      Track(step: -1, labels: ["Recorded", "Rings", "Woke up"]).padding(.top, Space.s6)

    case .tonight(let next):
      header(lead: "Your voice is the first thing they hear \(dayWord(next)). Night falls once you send it.") {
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

    case .sealed(_, let mine):
      header(lead: "What you'll hear is a secret. Sleep well.") { face(partner); Words("wakes you at \(Clock.time(mine.end))") }
      HStack(spacing: Space.s3) {
        sealedTile("🎙️", "\(name)'s voice")
        sealedTile("❓", "Your mission")
      }
      .padding(.top, Space.s6)
      // Like Alarmy: the app rings by itself only if it's still open in the background.
      Label("Leave the app open tonight, sound up: \(name)'s voice rings from here. Close it and your iPhone's alarm rings instead.", systemImage: "speaker.wave.2.fill")
        .font(.detail)
        .foregroundStyle(Palette.inkMuted)
        .padding(.top, Space.s4)

    case .waiting(let mine):
      header(
        lead: (model.notifications == .authorized ? "You'll get a notification when \(name) does. " : "")
          + "If nothing comes, a normal tone wakes you at \(Clock.time(mine.end))."
      ) {
        face(partner)
        Words("hasn't recorded it yet")
      }
      HStack(spacing: Space.s3) {
        emptyTile("🎙️", "\(name)'s voice", "Not recorded yet")
        emptyTile("❓", "Your mission", "Not picked yet")
      }
      .padding(.top, Space.s6)

    case .nobody:
      header(lead: "Nobody needs waking. Sleep in.") { Words("No alarm tomorrow") }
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
        // Opens it on its last step, everything kept (the sound too); sending again replaces it.
        Button {
          recording = RecordRequest(saved: model.sentVoice, minute: Clock.minuteOfDay(sent.fireAt, in: partner.timeZone), sound: model.sentSound)
        } label: {
          Label("Change it", systemImage: "pencil")
        }
        .buttonStyle(LipButtonStyle(kind: .secondary))
      case .youreUp(let morning):
        Button {
          play(morning.voice)
        } label: {
          Label(playing == morning.voice ? "Stop" : "Hear \(name) again", systemImage: playing == morning.voice ? "stop.fill" : "play.fill")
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
    Button { path.append(.them) } label: { FaceChip(name: partner.name, face: model.partnerFace) }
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

  /// Plays a voice, or stops it if it's the one playing. Its chip follows.
  private func play(_ url: URL) {
    if playing == url {
      player?.stop()
      playing = nil
      return
    }
    player?.stop()  // one at a time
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
