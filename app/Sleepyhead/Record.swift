import AVFoundation
import SwiftUI

// Setting their alarm, in one sheet like Clock's Add Alarm: your voice, the minute, the sentence, Send.

struct RecordRequest: Identifiable {
  let id = UUID()
  var saved: SavedAlarm?
  /// Start on this minute (theirs, after midnight) instead of a random one.
  var minute: Int?
  /// Open with the sentence field ready to type in.
  var focusSay = false
}

struct RecordSheet: View {
  let model: AppModel
  let partner: Person
  var saved: SavedAlarm?
  var startMinute: Int?
  var focusSay = false

  /// What will be sent: a new recording, or a saved one.
  private struct Voice: Equatable {
    var url: URL
    var duration: TimeInterval
    var savedOn: Date?
  }

  @State private var recorder = VoiceRecorder()
  @State private var voice: Voice?
  /// A sound that comes with the app: on its own, or under the voice.
  @State private var sound: AlarmSound?
  @State private var minute = 0.0
  @State private var say = ""
  /// `say` is a dare to do on camera, not a sentence to type.
  @State private var dare = false
  @State private var sending = false
  @State private var problem: String?
  @State private var micDenied = false
  @State private var sentAt: Date?
  @State private var player: AVAudioPlayer?
  @State private var rolls = 0
  @State private var ready = false
  @State private var editingMission = false
  @Environment(\.dismiss) private var dismiss

  private var name: String { partner.name }
  private var zone: TimeZone { partner.timeZone }
  private var morning: Clock.Morning? { partner.nextMorning }
  private var fireAt: Date? { morning?.date(minute: Int(minute)) }
  private var cleanSay: String { say.trimmingCharacters(in: .whitespacesAndNewlines) }

  /// The first minute still possible: the window's start, or two minutes from now when it's already open.
  private func lowest(_ morning: Clock.Morning) -> Int {
    let soon = Int((Date.now.addingTimeInterval(120).timeIntervalSince(morning.day) / 60).rounded(.up))
    return min(max(morning.window.start, soon), morning.window.end)
  }

  private var title: String { sentAt == nil ? "\(name)'s alarm" : "" }
  /// "today", "tomorrow" or "Thursday", for "Rings tomorrow at".
  private func day(_ morning: Clock.Morning) -> String {
    morning.name == "Today" || morning.name == "Tomorrow" ? morning.name.lowercased() : Clock.dayNames[morning.weekday]
  }

  var body: some View {
    NavigationStack { content }
      .interactiveDismissDisabled(recorder.isRecording || sending)
      .onAppear(perform: setUp)
      .onChange(of: recorder.isRecording) { (_: Bool, recording: Bool) in
        // Also covers the recorder stopping on its own at 30 seconds.
        if !recording, let url = recorder.recorded { voice = Voice(url: url, duration: recorder.duration) }
      }
      .onChange(of: recorder.failed) { (_: Bool, failed: Bool) in
        if failed { problem = ApiError(code: "empty_recording").localizedDescription }
      }
      .sensoryFeedback(.success, trigger: sentAt) { (_: Date?, new: Date?) -> Bool in new != nil }
      .sensoryFeedback(.impact(weight: .light), trigger: voice?.url) { (old: URL?, new: URL?) -> Bool in old == nil && new != nil }
      .sensoryFeedback(.error, trigger: problem) { (_: String?, new: String?) -> Bool in new != nil }
  }

  private var content: some View {
      ZStack {
        if let sentAt {
          NightEnd(
            model: model, partner: partner, fireAt: sentAt, say: cleanSay, dare: dare,
            savedNew: voice != nil && voice?.savedOn == nil
          ) { dismiss() }.transition(.step)
        } else if let morning {
          form(morning).transition(.step)
        } else {
          Screen {
            Display("\(name) has every day off.", size: 30).padding(.top, 24)
            Lead("When \(name) turns a morning on, you can set it here.").padding(.top, 10)
          } footer: {
            Button("Close") { dismiss() }.buttonStyle(PillStyle(prominent: false))
          }
        }
      }
      .animation(.settle, value: sentAt)
      .background(Palette.ground)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(isPresented: $editingMission) {
        MissionScreen(
          name: name, ideas: Sentence.ideas(me: model.state?.me.name ?? "I"), dareIdeas: Sentence.dares, say: $say, dare: $dare,
          focusOwn: focusSay)
      }
      .toolbar {
        if sentAt == nil {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
              if recorder.isRecording { try? recorder.stop() }
              player?.stop()
              dismiss()
            }
          }
        }
      }
  }

  private func setUp() {
    guard !ready else { return }
    ready = true
    if let morning {
      let low = lowest(morning)
      let high = max(low, morning.window.end)
      minute = Double(startMinute.map { min(max($0, low), high) } ?? Int.random(in: low...high))
    }
    if let saved {
      voice = Voice(url: SavedAlarms.shared.url(of: saved), duration: saved.duration, savedOn: saved.created)
      say = saved.say
      dare = saved.dare == true
    }
    if focusSay { editingMission = true }
  }

  // MARK: The form

  private func form(_ morning: Clock.Morning) -> some View {
    Screen {
      HStack(spacing: 6) {
        Overline("Your voice")
        if sound != nil { Text("· optional").font(.caption).foregroundStyle(Palette.secondary) }
      }
      .padding(.top, 16)
      voiceSection.padding(.top, 8)
      soundSection.padding(.top, 32).opacity(recorder.isRecording ? 0.35 : 1)

      HStack {
        Overline("Rings \(day(morning)) at")
        Spacer()
        Button {
          rolls += 1
          withAnimation(.settle) { minute = Double(Int.random(in: lowest(morning)...morning.window.end)) }
        } label: {
          Label {
            Text("Surprise me")
          } icon: {
            Image(systemName: "dice").symbolEffect(.wiggle, value: rolls)
          }
        }
        .buttonStyle(SmallPillStyle(prominent: false))
      }
      .padding(.top, 32)
      minuteSection(morning).opacity(recorder.isRecording ? 0.35 : 1)

      missionSection.padding(.top, 32).opacity(recorder.isRecording ? 0.35 : 1)
      if let problem, voice != nil { ErrorLine(problem) }
    } footer: {
      Text("\(name) won't know until it rings.").font(.subheadline).foregroundStyle(Palette.secondary)
      Button(sending ? "Sending…" : "Send to \(name)") { send() }
        .buttonStyle(PillStyle())
        .disabled((voice == nil && sound == nil) || sending || recorder.isRecording)
    }
    .animation(.settle, value: recorder.isRecording)
  }

  @ViewBuilder private var voiceSection: some View {
    if recorder.isRecording || (voice == nil && recorder.levels.count > 0 && problem == nil) {
      HStack(spacing: 14) {
        Button {
          do { try recorder.stop() } catch { problem = error.localizedDescription }
        } label: {
          Ball(size: 56, stop: true)
        }
        .buttonStyle(Pressable(scale: 0.93, bouncy: true))
        .accessibilityLabel("Stop recording")
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 8) {
            LiveDot(size: 9)
            Text("Recording").foregroundStyle(Palette.liveText)
            Text(clock(recorder.elapsed)).monospacedDigit().foregroundStyle(Palette.ink)
            Text("of \(clock(VoiceRecorder.maxSeconds))").foregroundStyle(Palette.secondary)
          }
          .font(.subheadline.weight(.bold))
          Bars(levels: recorder.levels.isEmpty ? [0.06] : Array(recorder.levels.suffix(24)), maxHeight: 26, width: 3)
        }
        Spacer(minLength: 0)
      }
      .padding(14)
      .background(Palette.live.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.live, lineWidth: 2))
    } else if let voice {
      HStack(spacing: 12) {
        Button {
          play(voice.url)
        } label: {
          Image(systemName: "play.fill")
            .foregroundStyle(Palette.onViolet)
            .frame(width: 44, height: 44)
            .background(Palette.violet, in: Circle())
        }
        .buttonStyle(Pressable(scale: 0.93))
        .accessibilityLabel("Listen")
        VStack(alignment: .leading, spacing: 2) {
          Text(voice.savedOn.map { "Saved · \($0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))" } ?? "Your recording")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.ink)
          Text(clock(voice.duration)).font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
        }
        Spacer(minLength: 0)
        Button(voice.savedOn == nil ? "Redo" : "Record new") { startRecording() }.buttonStyle(QuietStyle())
      }
      .padding(.vertical, 10)
      .padding(.leading, 10)
      .padding(.trailing, 6)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 22))
    } else {
      VStack(alignment: .leading, spacing: 10) {
        Button {
          startRecording()
        } label: {
          HStack(spacing: 14) {
            Ball(size: 56)
            VStack(alignment: .leading, spacing: 2) {
              Text("Tap to record").font(.headline).foregroundStyle(Palette.ink)
              Text(sound.map { "Your words play over \($0.name)." } ?? "Up to 30 seconds. It plays loud.")
                .font(.footnote)
                .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
          }
          .padding(14)
          .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(Pressable(scale: 0.98))
        if let problem {
          ErrorLine(problem)
          if micDenied { Button("Open Settings") { AppModel.openSettings() }.buttonStyle(SmallPillStyle()) }
        }
      }
    }
  }

  /// The app's sounds, for a night without the time (or the voice) to record: alone, or under the voice. One line, the
  /// list in a menu.
  private var soundSection: some View {
    HStack {
      Overline("Alarm sound")
      Spacer()
      // Toggles, not a Picker: a Picker in a menu drops its section headers.
      Menu {
        soundChoice(nil)
        ForEach(AlarmSound.Kind.allCases, id: \.self) { kind in
          Section(kind.rawValue) {
            ForEach(AlarmSound.allCases.filter { $0.kind == kind }) { soundChoice($0) }
          }
        }
      } label: {
        HStack(spacing: 6) {
          Text(sound.map { "\($0.emoji) \($0.name)" } ?? "None")
          Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
        }
      }
      .menuStyle(.button)
      .buttonStyle(SmallPillStyle(prominent: false))
      .accessibilityLabel("Alarm sound: \(sound?.name ?? "none")")
    }
    .sensoryFeedback(.selection, trigger: sound)
  }

  private func soundChoice(_ option: AlarmSound?) -> some View {
    Toggle(option.map { "\($0.emoji) \($0.name)" } ?? "None", isOn: Binding(get: { sound == option }, set: { _ in pick(option) }))
  }

  private func pick(_ option: AlarmSound?) {
    player?.stop()
    sound = option
    if let url = option?.url { play(url) }  // hear it on pick
  }

  private func minuteSection(_ morning: Clock.Morning) -> some View {
    let low = lowest(morning)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(fireAt.map { Clock.time($0, in: zone) } ?? "")
          .font(.system(size: 56, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(Palette.violetText)
          .contentTransition(.numericText())
        if !Clock.sameClock(as: zone), let fireAt {
          Text("their time\n\(Clock.time(fireAt)) for you").font(.subheadline).foregroundStyle(Palette.secondary)
        }
      }
      if morning.window.end > low {
        Slider(value: $minute, in: Double(low)...Double(morning.window.end), step: 1) {
          Text("The minute \(name)'s alarm rings")
        } minimumValueLabel: {
          Text(Clock.time(morning.date(minute: low), in: zone)).font(.footnote).foregroundStyle(Palette.secondary)
        } maximumValueLabel: {
          Text(Clock.time(morning.end, in: zone)).font(.footnote).foregroundStyle(Palette.secondary)
        }
        .tint(Palette.violet)
        .accessibilityValue(fireAt.map { Clock.time($0, in: zone) } ?? "")
        .sensoryFeedback(.selection, trigger: Int(minute))
        .padding(.top, 8)
      }
    }
    .padding(.top, 4)
  }

  /// The wake-up mission the way Alarmy shows it: one row saying what it is, the choosing on its own screen.
  private var missionSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      Overline("Wake-up mission")
      MissionCard(name: name, say: cleanSay, dare: dare) { editingMission = true }
    }
  }

  // MARK: Actions

  private func startRecording() {
    player?.stop()
    problem = nil
    micDenied = false
    voice = nil
    Task {
      do {
        try await recorder.start()
      } catch let error as ApiError where error.code == "no_microphone" {
        micDenied = true
        problem = error.localizedDescription
      } catch {
        problem = error.localizedDescription
      }
    }
  }

  private func play(_ url: URL) {
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
  }

  private func send() {
    guard voice != nil || sound != nil, let at = fireAt else { return }
    player?.stop()
    sending = true
    problem = nil
    Task {
      do {
        let audio: URL
        if let voice, let sound {
          audio = try sound.under(voice.url)
        } else if let voice {
          audio = voice.url
        } else if let url = sound?.url {
          audio = url
        } else {
          throw ApiError(code: "no_sound")
        }
        // A new recording is kept for another night; a saved one already is.
        try await model.send(
          audio: audio, voice: voice?.url, sound: sound, at: at, say: cleanSay, dare: dare,
          saveAs: voice?.savedOn == nil ? voice?.duration : nil, reusing: voice?.savedOn == nil ? nil : saved)
        sentAt = at
      } catch {
        problem = error.localizedDescription  // the voice and the minute stay: fix and send again
      }
      sending = false
    }
  }

  private func clock(_ seconds: TimeInterval) -> String {
    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
  }
}

// MARK: 3 · The peak after Send: your voice lands on their face

struct NightEnd: View {
  let model: AppModel
  let partner: Person
  let fireAt: Date
  var say = ""
  var dare = false
  /// A new recording was kept on this phone.
  var savedNew = false
  let done: () -> Void
  @State private var landed = UIAccessibility.isReduceMotionEnabled

  var body: some View {
    let name = partner.name
    let zone = partner.timeZone
    VStack(spacing: 0) {
      Spacer()
      ZStack {
        Circle()
          .fill(RadialGradient(colors: [Palette.violet.opacity(0.28), .clear], center: .center, startRadius: 10, endRadius: 120))
          .frame(width: 240, height: 240)
          .scaleEffect(landed ? 1 : 0.6)
        Avatar(name: name, image: model.replyThumbnail, size: 132, ring: true)
        VoiceBubble()
          .offset(x: landed ? 70 : 150, y: landed ? -52 : -170)
          .scaleEffect(landed ? 1 : 0.7)
          .opacity(landed ? 1 : 0)
        Text("🤫")
          .font(.system(size: 34))
          .offset(x: -66, y: 58)
          .scaleEffect(landed ? 1 : 0.3)
          .opacity(landed ? 1 : 0)
      }
      .accessibilityHidden(true)
      Text("Set for \(Clock.time(fireAt, in: zone)).")
        .font(.system(size: 34, weight: .semibold, design: .rounded))
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(.top, 28)
        .accessibilityAddTraits(.isHeader)
      Text("\(name) has no idea." + (Clock.sameClock(as: zone) ? "" : " That's \(Clock.time(fireAt)) for you."))
        .font(.body)
        .foregroundStyle(Palette.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
      if !say.isEmpty {
        Text(dare ? "To stop it, on camera: “\(say)”" : "To stop it: “\(say)”")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Palette.peachInk)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(Palette.peach, in: Capsule())
          .padding(.top, 20)
      }
      Spacer()
      Button("Done", action: done).buttonStyle(PillStyle())
      Caption(savedNew ? "Saved, to send again another night." : "Changed your mind? Record again any time before it rings.")
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 16)
    .frame(maxWidth: .infinity)
    .background(Palette.ground)
    .toolbar(.hidden, for: .navigationBar)
    .onAppear {
      guard !landed else { return }
      withAnimation(.spring(duration: 0.7, bounce: 0.35).delay(0.15)) { landed = true }
    }
  }
}

/// Your voice, as a little bubble of bars.
struct VoiceBubble: View {
  var body: some View {
    HStack(spacing: 3) {
      ForEach([8.0, 16, 22, 12, 18, 10], id: \.self) { height in
        Capsule().fill(Palette.violet).frame(width: 3, height: height)
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 40)
    .background(Palette.ground, in: Capsule())
    .shadow(color: Palette.ink.opacity(0.18), radius: 10, y: 6)
  }
}

/// The wake-up mission on its own screen, like Alarmy's missions: none, a sentence to type or a dare to do on camera,
/// each from the ideas or in their own words.
struct MissionScreen: View {
  let name: String
  let ideas: [String]
  let dareIdeas: [String]
  @Binding var say: String
  @Binding var dare: Bool
  var focusOwn = false
  @State private var own = ""
  @FocusState private var ownFocused: Bool
  @Environment(\.dismiss) private var dismiss

  private var shown: [String] { dare ? dareIdeas : ideas }
  private var ownPicked: Bool { ownFocused || (!say.isEmpty && say == own && !shown.contains(say)) }

  var body: some View {
    Screen {
      Picker("Mission", selection: $dare) {
        Text("Type a sentence").tag(false)
        Text("Do a dare").tag(true)
      }
      .pickerStyle(.segmented)
      Lead(
        dare
          ? "To stop the alarm, \(name) does your dare on camera, and you get the clip. Until then, it rings again every 3 minutes."
          : "To stop the alarm, \(name) types your sentence. Until then, it rings again every 3 minutes."
      )
      .padding(.top, 16)
      VStack(spacing: 0) {
        choice("None", picked: say.isEmpty) { say = "" }
        ForEach(shown, id: \.self) { idea in
          Divider().overlay(Palette.border).padding(.leading, 52)
          choice(idea, picked: say == idea) { say = idea }
        }
      }
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 20))
      .padding(.top, 20)

      Overline(dare ? "Or write your own dare" : "Or write your own").padding(.top, 24)
      HStack(spacing: 10) {
        TextField(dare ? "Your dare" : "Your words", text: $own)
          .focused($ownFocused)
          .submitLabel(.done)
          .font(.body.weight(.semibold))
          .accessibilityLabel(dare ? "Your own dare for \(name) to do" : "Your own sentence for \(name) to type")
        let emoji = Sentence.emojiCount(own)
        Text("\(own.count)/\(Sentence.maxLength)" + (emoji > 0 ? " · \(emoji)/\(Sentence.maxEmoji) emoji" : ""))
          .font(.caption)
          .monospacedDigit()
          .foregroundStyle(Palette.secondary)
          .fixedSize()
      }
      .padding(.horizontal, 14)
      .frame(minHeight: 52)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ownPicked ? Palette.violet : Palette.border, lineWidth: ownPicked ? 2 : 1))
      .animation(.press, value: ownPicked)
      .padding(.top, 8)
      Text(dare ? "Filmed with their voice playing. You'll get the clip." : "Emojis must be the exact ones.")
        .font(.footnote).foregroundStyle(Palette.secondary).padding(.top, 8)
    } footer: {
      Button("Done") { dismiss() }.buttonStyle(PillStyle())
    }
    .navigationTitle("Wake-up mission")
    .navigationBarTitleDisplayMode(.inline)
    .sensoryFeedback(.selection, trigger: say)
    .onChange(of: dare) { _, _ in
      // Another kind of mission: a sentence doesn't carry over as a dare, or the other way round.
      say = ""
      own = ""
    }
    .onAppear {
      guard !shown.contains(say) else { return }
      own = say
      if focusOwn {
        Task {
          try? await Task.sleep(for: .milliseconds(500))  // after the screen has slid in
          ownFocused = true
        }
      }
    }
    .onChange(of: own) { _, now in
      let kept = Sentence.clamp(now)
      if kept != now { own = kept } else if ownFocused { say = now }
    }
    .onChange(of: ownFocused) { _, focused in
      if focused, !own.isEmpty { say = own }
    }
  }

  private func choice(_ text: String, picked: Bool, action: @escaping () -> Void) -> some View {
    Button {
      ownFocused = false
      action()
    } label: {
      HStack(spacing: 14) {
        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(picked ? Palette.violet : Palette.secondary.opacity(0.5))
          .contentTransition(.symbolEffect(.replace))
        Text(text).font(.body.weight(picked ? .semibold : .regular)).foregroundStyle(Palette.ink)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 52)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(picked ? .isSelected : [])
  }
}

/// The wake-up mission in the sheet: the sentence written large, a caret blinking after it, the way Sam will type it.
/// Empty, a dashed invitation.
private struct MissionCard: View {
  let name: String
  let say: String
  var dare = false
  let action: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var caretOn = true

  var body: some View {
    Button(action: action) {
      if say.isEmpty { empty } else { filled }
    }
    .buttonStyle(Pressable(scale: 0.98))
    .task {
      // A TimelineView in a button's label never ticked; a plain loop does.
      guard !reduceMotion else { return }
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(550))
        caretOn.toggle()
      }
    }
  }

  private var filled: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Image(systemName: dare ? "figure.dance" : "keyboard")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Palette.violetText)
          .frame(width: 30, height: 30)
          .background(Palette.ground, in: Circle())
        Text(dare ? "\(name) does this on camera to stop it" : "\(name) types this to stop it")
          .font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary)
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary.opacity(0.6))
      }
      // Two copies laid out alike: the words, then only the caret on top, faded in and out. A colour change inside
      // one Text didn't redraw.
      ZStack(alignment: .topLeading) {
        line(words: Palette.ink, caret: .clear)
        // A dare isn't typed: no caret.
        if !dare { line(words: .clear, caret: Palette.violet).opacity(caretOn ? 1 : 0).accessibilityHidden(true) }
      }
      .font(SentenceStyle.chip)
      .frame(maxWidth: .infinity, alignment: .leading)
      Text("Until then, it rings again every 3 minutes.").font(.footnote).foregroundStyle(Palette.secondary)
    }
    .padding(16)
    .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 22))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      dare
        ? "Wake-up mission: \(name) does “\(say)” on camera to stop the alarm. Change it."
        : "Wake-up mission: \(name) types “\(say)” to stop the alarm. Change it.")
  }

  private func line(words: Color, caret: Color) -> Text {
    Text("\(Text(say).foregroundStyle(words))\(Text("|").fontWeight(.light).foregroundStyle(caret))")
  }

  private var empty: some View {
    HStack(spacing: 12) {
      Image(systemName: "plus")
        .font(.footnote.weight(.bold))
        .foregroundStyle(Palette.onViolet)
        .frame(width: 30, height: 30)
        .background(Palette.violet, in: Circle())
      VStack(alignment: .leading, spacing: 2) {
        Text("Give \(name) a wake-up mission").font(.subheadline.weight(.bold)).foregroundStyle(Palette.violetText)
        Text("A sentence to type, or a dare to do on camera.").font(.footnote).foregroundStyle(Palette.secondary)
      }
      Spacer(minLength: 0)
    }
    .padding(16)
    .overlay(
      RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.violet.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
    )
    .contentShape(RoundedRectangle(cornerRadius: 22))
  }
}
