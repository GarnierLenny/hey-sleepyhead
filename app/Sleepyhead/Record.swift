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
  @State private var minute = 0.0
  @State private var say = ""
  @State private var sending = false
  @State private var problem: String?
  @State private var micDenied = false
  @State private var sentAt: Date?
  @State private var player: AVAudioPlayer?
  @State private var rolls = 0
  @State private var ready = false
  @FocusState private var sayFocused: Bool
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
          NightEnd(model: model, partner: partner, fireAt: sentAt, say: cleanSay, savedNew: voice?.savedOn == nil) { dismiss() }.transition(.step)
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
    }
    if focusSay {
      Task {
        try? await Task.sleep(for: .milliseconds(500))  // after the sheet has slid up
        sayFocused = true
      }
    }
  }

  // MARK: The form

  private func form(_ morning: Clock.Morning) -> some View {
    Screen {
      Overline("Your voice").padding(.top, 12)
      voiceSection.padding(.top, 8)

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
      .padding(.top, 22)
      minuteSection(morning).opacity(recorder.isRecording ? 0.35 : 1)

      sentenceSection.padding(.top, 22).opacity(recorder.isRecording ? 0.35 : 1)
      if let problem, voice != nil { ErrorLine(problem) }
    } footer: {
      Text("\(name) won't know until it rings.").font(.subheadline).foregroundStyle(Palette.secondary)
      Button(sending ? "Sending…" : "Send to \(name)") { send() }
        .buttonStyle(PillStyle())
        .disabled(voice == nil || sending || recorder.isRecording)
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
              Text("Up to 30 seconds. It plays loud.").font(.footnote).foregroundStyle(Palette.secondary)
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

  private var sentenceSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 6) {
        Overline("Make \(name) type it")
        Text(saved?.say.isEmpty == false && say == saved?.say ? "· came with this alarm" : "· optional")
          .font(.caption)
          .foregroundStyle(Palette.secondary)
      }
      HStack(spacing: 10) {
        TextField("I'm up, I promise", text: $say)
          .focused($sayFocused)
          .submitLabel(.done)
          .font(.body.weight(.semibold))
          .accessibilityLabel("A sentence \(name) has to type to stop the alarm. Optional.")
        let emoji = Sentence.emojiCount(say)
        Text("\(say.count)/\(Sentence.maxLength)" + (emoji > 0 ? " · \(emoji)/\(Sentence.maxEmoji) emoji" : ""))
          .font(.caption)
          .monospacedDigit()
          .foregroundStyle(Palette.secondary)
          .fixedSize()
      }
      .padding(.horizontal, 14)
      .frame(minHeight: 52)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
      .overlay(
        RoundedRectangle(cornerRadius: 16).strokeBorder(sayFocused ? Palette.violet : Palette.border, lineWidth: sayFocused ? 2 : 1)
      )
      .animation(.press, value: sayFocused)
      .onChange(of: say) { _, now in
        let kept = Sentence.clamp(now)
        if kept != now { say = kept }
      }
      .padding(.top, 8)

      Text("Ideas").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 12)
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(Sentence.ideas(me: model.state?.me.name ?? "I"), id: \.self) { idea in
            Button(idea) { say = idea }.buttonStyle(ChipStyle(selected: say == idea))
          }
        }
        .padding(.horizontal, 20)
      }
      .scrollIndicators(.hidden)
      .padding(.horizontal, -20)
      .padding(.top, 6)
      Text("Until \(name) types it, the alarm comes back every 3 minutes. Emojis must be the exact ones.")
        .font(.footnote)
        .foregroundStyle(Palette.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
    }
  }

  // MARK: Actions

  private func startRecording() {
    player?.stop()
    problem = nil
    micDenied = false
    voice = nil
    sayFocused = false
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
    guard let voice, let at = fireAt else { return }
    player?.stop()
    sayFocused = false
    sending = true
    problem = nil
    Task {
      do {
        // A new recording is kept for another night; a saved one already is.
        try await model.send(
          voice: voice.url, at: at, say: cleanSay, saveAs: voice.savedOn == nil ? voice.duration : nil,
          reusing: voice.savedOn == nil ? nil : saved)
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
        Text("To stop it: “\(say)”")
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
