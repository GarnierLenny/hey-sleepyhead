import AVFoundation
import SwiftUI

// Setting their alarm, at night: four short steps like a Duolingo lesson, one question per screen. Your voice, a
// sound under it, their mission, what they get. Then Send, and the night ends in the dark: "Sent. Sam has no idea."

struct RecordRequest: Identifiable {
  let id = UUID()
  var saved: SavedAlarm?
  /// Start on this minute (theirs, after midnight) instead of a random one.
  var minute: Int?
  /// Open on their mission (Home's "Their mission" tile).
  var focusSay = false
  /// Change it: the sound it had, picked again.
  var sound: AlarmSound?
}

struct RecordSheet: View {
  let model: AppModel
  let partner: Person
  var saved: SavedAlarm?
  var startMinute: Int?
  var focusSay = false
  /// The sound the alarm being changed had.
  var startSound: AlarmSound?

  /// What will be sent: a new recording, or a saved one.
  private struct Voice: Equatable {
    var url: URL
    var duration: TimeInterval
    var savedOn: Date?
    /// The clean take, while `url` is a saturated copy of it.
    var original: URL?
  }

  enum Step: Int { case voice, sound, mission, review }

  @State private var step = Step.voice
  @State private var recorder = VoiceRecorder()
  @State private var voice: Voice?
  /// A sound that comes with the app: on its own, or under the voice.
  @State private var sound: AlarmSound?
  @State private var minute = 0.0
  @State private var say = ""
  /// `say` is a dare to do on camera, not a sentence to type.
  @State private var dare = false
  @State private var own = ""
  @FocusState private var ownFocused: Bool
  @State private var sending = false
  @State private var problem: String?
  @State private var micDenied = false
  @State private var sentAt: Date?
  @State private var player: AVAudioPlayer?
  @State private var playing: URL?
  @State private var ready = false
  @State private var plusSheet = false
  /// How long the sound playing lasts, for its ring.
  @State private var playingLength = 0.0
  /// A theme chip was tapped: the sound list scrolls to that theme.
  /// A theme chip's target: the scroll id of its section (sounds or dares).
  @State private var jumpTo: String?
  /// How hard your voice is pushed: 0 clean, 1 blown out, named in five levels.
  @State private var saturation = 0.0
  /// The clean take as bars, for the card's waveform.
  @State private var waveBars: [Float] = []
  private static let saturations = ["Clean", "Warm", "Crunchy", "Fried", "Blown out"]
  /// The last step change went forward: the next step slides in from the trailing edge, Back from the leading one.
  @State private var forward = true
  /// Every pick in the sheet (a sound, a kind of mission, an idea): one tick each.
  @State private var picks = 0
  @Environment(\.dismiss) private var dismiss

  private var stepSlide: AnyTransition {
    Motion.moves ? .push(from: forward ? .trailing : .leading) : .opacity
  }

  /// Free: the Classic sounds, and one dare a week.
  private func locked(_ option: AlarmSound?) -> Bool { !model.plus && option.map { $0.kind != .classic } == true }
  private var dareLocked: Bool { !model.plus && DareWeek.used }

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

  /// "today", "tomorrow" or "Thursday".
  private func day(_ morning: Clock.Morning) -> String {
    morning.name == "Today" || morning.name == "Tomorrow" ? morning.name.lowercased() : Clock.dayNames[morning.weekday]
  }

  var body: some View {
    content
      .sheet(isPresented: $plusSheet) { PlusSheet(model: model) }
      .interactiveDismissDisabled(recorder.isRecording || sending)
      .onAppear(perform: setUp)
      .onChange(of: recorder.isRecording) { (_: Bool, recording: Bool) in
        // Also covers the recorder stopping on its own at 30 seconds.
        if !recording, let url = recorder.recorded { voice = Voice(url: url, duration: recorder.duration) }
      }
      .onChange(of: recorder.failed) { (_: Bool, failed: Bool) in
        if failed { problem = ApiError(code: "empty_recording").localizedDescription }
      }
      .sensoryFeedback(.thump, trigger: sentAt) { (_: Date?, new: Date?) -> Bool in new != nil }
      .sensoryFeedback(.tap, trigger: recorder.isRecording)
      .sensoryFeedback(.buzz, trigger: problem) { (_: String?, new: String?) -> Bool in new != nil }
      .sensoryFeedback(.tick, trigger: picks)
  }

  @ViewBuilder private var content: some View {
    ZStack {
      if let sentAt {
        NightEnd(partner: partner, fireAt: sentAt, savedNew: voice != nil && voice?.savedOn == nil) { dismiss() }
          .transition(.step)
      } else if let morning {
        VStack(spacing: 0) {
          LessonHeader(progress: Double(step.rawValue + 1) / 4) { close() }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.s3)
          ScrollViewReader { scroller in
            ScrollView {
              // A container around the step: as the scroll view's only child, its transition would be ignored.
              ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) { stepBody(morning) }
                  .padding(.horizontal, Space.gutter)
                  .padding(.bottom, Space.s6)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .id(step)
                  .transition(stepSlide)
              }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: jumpTo) { _, id in
              guard let id else { return }
              withAnimation(.move) { scroller.scrollTo(id, anchor: .top) }
              jumpTo = nil
            }
          }
          footer
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.s3)
            .padding(.bottom, Space.s2)
        }
        .transition(.step)
      } else {
        dayOff
      }
    }
    .animation(.move, value: step)
    .animation(.settle, value: sentAt)
    .background(Palette.surface)
  }

  private var dayOff: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      Display("\(name) has every day off.").padding(.top, Space.s12)
      Lead("When \(name) turns a morning on, you can set it here.")
      Spacer()
      Button("Close") { dismiss() }.buttonStyle(LipButtonStyle(kind: .secondary))
    }
    .padding(Space.gutter)
  }

  private func setUp() {
    guard !ready else { return }
    ready = true
    if let morning {
      let low = lowest(morning)
      let high = max(low, morning.window.end)
      minute = Double(startMinute.map { min(max($0, low), high) } ?? Int.random(in: low...high))
    }
    if sound == nil { sound = startSound }
    if let saved {
      voice = Voice(url: SavedAlarms.shared.url(of: saved), duration: saved.duration, savedOn: saved.created)
      say = saved.say
      dare = saved.dare == true
      step = .review
    } else if focusSay {
      step = .mission
    }
    if !say.isEmpty, !ideas.contains(say) { own = say }
    #if DEBUG
      // `-sampleVoice`: the bundled sample stands in for a recording (the simulator has no one to record).
      if voice == nil, ProcessInfo.processInfo.arguments.contains("-sampleVoice"),
        let url = Bundle.main.url(forResource: "Sample", withExtension: "caf"), let file = try? AVAudioFile(forReading: url)
      {
        voice = Voice(url: url, duration: Double(file.length) / file.processingFormat.sampleRate)
      }
    #endif
  }

  private func close() {
    if recorder.isRecording { try? recorder.stop() }
    player?.stop()
    dismiss()
  }

  // MARK: The four steps

  @ViewBuilder private func stepBody(_ morning: Clock.Morning) -> some View {
    switch step {
    case .voice: voiceStep
    case .sound: soundStep
    case .mission: missionStep.contentTransition(.identity)  // words swap at once; a crossfade stacks two texts
    case .review: reviewStep(morning)
    }
  }

  private func title<W: View>(_ lead: String, @ViewBuilder words: () -> W) -> some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      HomeSentence { words() }
      Lead(lead)
    }
    .padding(.top, Space.s8)
  }

  /// Your voice, as a word you can press to hear it.
  private func voiceChip(_ voice: Voice) -> some View {
    Button { play(voice.url) } label: { VoiceChip(duration: voice.duration, playing: playing == voice.url) }
      .buttonStyle(Pressable())
  }

  // 1 · Your voice

  @ViewBuilder private var voiceStep: some View {
    title(voice == nil ? "Say good morning, sing, whisper. Anything goes." : "Next, a sound under it, if you like.") {
      if let voice {
        Words("\(name) wakes up to")
        voiceChip(voice)
      } else {
        Words("\(name) wakes up to…")
      }
    }
    voiceCard.padding(.top, Space.s6)
    if let problem {
      ErrorLine(problem)
      if micDenied { Button("Open Settings") { AppModel.openSettings() }.buttonStyle(LipButtonStyle(kind: .secondary, small: true, block: false)) }
    }
  }

  /// Push your voice into distortion, for a morning that sounds like a stadium PA. Smooth, no notches: the level's
  /// name changes (with a tick) as you cross into it, the bars above square up as you drag, letting go plays it.
  private var saturationControl: some View {
    let stop = Int((saturation * 4).rounded())
    return VStack(alignment: .leading, spacing: Space.s2) {
      HStack(alignment: .firstTextBaseline) {
        Eyebrow("Saturation")
        Spacer()
        Text(Self.saturations[stop])
          .font(.bodyStrong)
          .foregroundStyle(stop >= 3 ? Palette.alarmText : Palette.violetText)
          .contentTransition(.numericText())
      }
      Slider(value: $saturation, in: 0...1) { editing in
        if !editing { saturate() }
      }
      .tint(stop >= 3 ? Palette.alarm : Palette.violet)
      .accessibilityValue(Self.saturations[stop])
    }
    .animation(.quick, value: stop)
    .sensoryFeedback(.tick, trigger: stop)
  }

  /// A saturated copy of the clean take becomes the voice (or the clean take again at 0), then plays.
  private func saturate() {
    guard var new = voice else { return }
    let clean = new.original ?? new.url
    player?.stop()
    playing = nil
    if saturation < 0.02 {
      new.url = clean
      new.original = nil
    } else {
      do {
        new.url = try AlarmSound.saturate(clean, amount: saturation)
        new.original = clean
      } catch {
        problem = error.localizedDescription
        return
      }
    }
    voice = new
    play(new.url)
  }

  @ViewBuilder private var voiceCard: some View {
    if recorder.isRecording || (voice == nil && recorder.levels.count > 0 && problem == nil) {
      HStack(spacing: Space.s4) {
        Button {
          do { try recorder.stop() } catch { problem = error.localizedDescription }
        } label: {
          RoundedRectangle(cornerRadius: 5)
            .fill(Palette.onAlarm)
            .frame(width: 20, height: 20)
            .frame(width: 64, height: 64)
            .lipped(Circle(), fill: Palette.alarm, lip: Palette.alarmLip)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel("Stop recording")
        VStack(alignment: .leading, spacing: Space.s2) {
          HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            LiveDot(size: 10)
            Eyebrow("Recording", color: Palette.alarmText)
            Text(clock(recorder.elapsed)).font(.titleText).monospacedDigit().foregroundStyle(Palette.ink)
            Text("of \(clock(VoiceRecorder.maxSeconds))").font(.detail).foregroundStyle(Palette.inkMuted)
          }
          Bars(levels: recorder.levels.isEmpty ? [0.06] : Array(recorder.levels.suffix(24)), color: Palette.alarm, maxHeight: 28, width: 4)
        }
        Spacer(minLength: 0)
      }
      .padding(Space.s6)
      .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).strokeBorder(Palette.alarm, lineWidth: 2))
    } else if let voice {
      // One object: your voice, as bars you can hear, and the saturation that changes it right under them.
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .firstTextBaseline) {
          Text(
            "\(voice.savedOn.map { "Saved \($0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))" } ?? "Your voice")\(Text(" · \(clock(voice.duration))").foregroundStyle(Palette.inkMuted))"
          )
          .font(.bodyStrong)
          .monospacedDigit()
          Spacer()
          Button(voice.savedOn == nil ? "Redo" : "Record new") { startRecording() }.buttonStyle(QuietStyle())
        }
        HStack(spacing: Space.s4) {
          Button { play(voice.url) } label: {
            PlayStop(playing: playing == voice.url, size: 48, ink: Palette.onViolet)
              .lipped(Circle(), fill: Palette.violet, lip: Palette.violetLip)
          }
          .buttonStyle(Pressable())
          .accessibilityLabel(playing == voice.url ? "Stop" : "Listen")
          // While it plays, the bars fill from the left: the one progress you need.
          TimelineView(.animation(paused: playing != voice.url)) { _ in
            VoiceWave(
              bars: waveBars, amount: saturation,
              progress: playing == voice.url ? player.map { $0.currentTime / max($0.duration, 0.01) } : nil)
          }
        }
        .padding(.top, Space.s2)
        Rectangle().fill(Palette.violet.opacity(0.15)).frame(height: 2).padding(.vertical, Space.s4)
        saturationControl
      }
      .padding(Space.s6)
      .background(Palette.violetSoft, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
      .task(id: voice.original ?? voice.url) { waveBars = (try? AlarmSound.bars(voice.original ?? voice.url, count: 32)) ?? [] }
    } else {
      Button {
        startRecording()
      } label: {
        HStack(spacing: Space.s4) {
          Image(systemName: "mic.fill")
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(Palette.onViolet)
            .frame(width: 64, height: 64)
            .lipped(Circle(), fill: Palette.violet, lip: Palette.violetLip)
          VStack(alignment: .leading, spacing: 2) {
            Text("Tap to record").font(.titleText)
            Text("Up to 30 seconds. It plays loud.").font(.detail).foregroundStyle(Palette.inkMuted)
          }
        }
        .padding(Space.s6)
      }
      .buttonStyle(LipCardStyle())
    }
  }

  // 2 · Over a sound

  /// What each theme is, under its name.
  private static func line(_ kind: AlarmSound.Kind) -> String {
    switch kind {
    case .classic: "The usual"
    case .scenes: "Your voice, in character"
    case .funny: "Wake up laughing"
    case .animals: "The whole farm"
    case .engines: "Vroom"
    case .everyday: "The house wakes you"
    case .retro: "Insert coin"
    case .anime: "Opening theme energy"
    case .sports: "Game day"
    case .classical: "Grand awakening"
    case .marching: "Fall in"
    case .seasonal: "For the holidays"
    case .world: "Around the world"
    case .calm: "Eases them up"
    case .hardcore: "No mercy"
    }
  }

  @ViewBuilder private var soundStep: some View {
    title(voice == nil ? "It plays on its own, loud. Pick one." : "It plays under your voice. Or pick none.") { Words("Over a sound?") }
    // The themes, as a row of jumps to each list.
    ScrollView(.horizontal) {
      HStack(spacing: Space.s2) {
        ForEach(AlarmSound.Kind.allCases, id: \.self) { kind in
          Button(kind.rawValue) { jumpTo = "theme-\(kind.rawValue)" }.buttonStyle(PillChipStyle())
        }
      }
      .padding(.horizontal, Space.gutter)
      .padding(.bottom, Radius.lip)
    }
    .scrollIndicators(.hidden)
    .padding(.horizontal, -Space.gutter)
    .padding(.top, Space.s6)
    VStack(alignment: .leading, spacing: Space.s2) {
      if voice != nil { soundRow(nil) }
      ForEach(AlarmSound.Kind.allCases, id: \.self) { kind in
        HStack(alignment: .center) {
          VStack(alignment: .leading, spacing: 2) {
            Eyebrow(kind.rawValue)
            Text(Self.line(kind)).font(.detail).foregroundStyle(Palette.inkMuted)
          }
          Spacer()
          if kind != .classic && !model.plus { PlusTag() }
        }
        .padding(.top, Space.s5)
        .id("theme-\(kind.rawValue)")  // not the kind itself: the chip row's own ids are the kinds
        ForEach(AlarmSound.allCases.filter { $0.kind == kind }) { soundRow($0) }
      }
    }
    .padding(.top, Space.s4)
  }

  /// One sound: pick it with the row, hear it first with its own ▶. A Plus one can be heard too (finding a sound you
  /// love is what sells Plus); picking it opens Plus.
  private func soundRow(_ option: AlarmSound?) -> some View {
    let picked = sound == option
    let plus = locked(option)
    return HStack(spacing: Space.s3) {
      Button {
        if plus {
          player?.stop()
          playing = nil
          plusSheet = true
        } else {
          pick(option)
        }
      } label: {
        HStack(spacing: Space.s3) {
          if let option {
            Text(option.emoji)
              .font(.system(size: 20))
              .frame(width: 36, height: 36)
              .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
              .overlay(alignment: .topTrailing) { if plus { PlusLock(size: 20).offset(x: 6, y: -6) } }
          }
          Text(option?.name ?? "None").font(picked ? .bodyStrong : .bodyText).foregroundStyle(plus ? Palette.inkMuted : Palette.ink)
          Spacer(minLength: 0)
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(plus ? "\(option?.name ?? ""), Plus" : option?.name ?? "None")
      .accessibilityAddTraits(picked ? .isSelected : [])
      if let option, let url = option.url {
        Button { play(url) } label: {
          PlayStop(playing: playing == url, length: playingLength)
            .lipped(Circle(), fill: Palette.surface, stroke: Palette.lineControl, lip: Palette.lineControl)
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(playing == url ? "Stop \(option.name)" : "Hear \(option.name)")
      }
    }
    .padding(.leading, Space.s4)
    .padding(.trailing, Space.s3)
    .padding(.vertical, Space.s2)
    .lipped(
      RoundedRectangle(cornerRadius: Radius.md, style: .continuous), fill: picked ? Palette.violetSoft : Palette.surface,
      stroke: picked ? Palette.violet : Palette.lineControl, lip: picked ? Palette.violetLip : Palette.lineControl)
  }

  private func pick(_ option: AlarmSound?) {
    picks += 1
    player?.stop()
    sound = option
    if let url = option?.url { play(url) }  // hear it on pick
  }

  // 3 · Their mission

  private var ideas: [String] { dare ? Sentence.dares : Sentence.ideas(me: model.state?.me.name ?? "I") }
  private var ownPicked: Bool { ownFocused || (!say.isEmpty && say == own && !ideas.contains(say)) }

  @ViewBuilder private var missionStep: some View {
    title(dare ? "8 seconds on camera. You get the clip." : "Until they do, it rings every 3 minutes.") {
      Words("How does")
      FaceChip(name: name, face: model.partnerFace)
      Words("stop it?")
    }
    HStack(spacing: Space.s3) {
      kindCard("⌨️", "Type a sentence", picked: !dare) { setDare(false) }
      if dareLocked {
        lockedDareCard
      } else {
        kindCard("💃", "Do a dare", picked: dare, note: model.plus ? nil : "1 free this week") { setDare(true) }
      }
    }
    .fixedSize(horizontal: false, vertical: true)  // both cards as tall as the taller one
    .padding(.top, Space.s6)
    HStack(spacing: Space.s2) {
      TextField(dare ? "Write your own dare" : "Write your own", text: $own)
        .focused($ownFocused)
        .submitLabel(.done)
        .accessibilityLabel(dare ? "Your own dare for \(name) to do" : "Your own sentence for \(name) to type")
      let emoji = Sentence.emojiCount(own)
      if !own.isEmpty {
        Text("\(own.count)/\(Sentence.maxLength)" + (emoji > 0 ? " · \(emoji)/\(Sentence.maxEmoji) emoji" : ""))
          .font(.note)
          .monospacedDigit()
          .foregroundStyle(Palette.inkMuted)
          .fixedSize()
      }
    }
    .field(focused: ownPicked)
    .padding(.top, Space.s6)
    Text(dare ? "Something they can do in 8 seconds." : "Emojis must be the exact ones.")
      .font(.detail)
      .foregroundStyle(Palette.inkMuted)
      .padding(.top, Space.s2)
    // The ready-made ones swap at once: two lists crossfading would stack their words.
    Group {
      if dare {
        dareFamilies
      } else {
        Eyebrow("Or pick one").padding(.top, Space.s8)
        VStack(spacing: Space.s2) { ForEach(ideas, id: \.self) { ideaRow($0) } }.padding(.top, Space.s3)
      }
    }
    .transition(.identity)
  }

  /// The dares by family, like the sounds: a row of jumps, then each family under its name.
  @ViewBuilder private var dareFamilies: some View {
    Eyebrow("Or pick a dare").padding(.top, Space.s8)
    ScrollView(.horizontal) {
      HStack(spacing: Space.s2) {
        ForEach(Sentence.dareFamilies, id: \.name) { family in
          Button(family.name) { jumpTo = "dares-\(family.name)" }.buttonStyle(PillChipStyle())
        }
      }
      .padding(.horizontal, Space.gutter)
      .padding(.bottom, Radius.lip)
    }
    .scrollIndicators(.hidden)
    .padding(.horizontal, -Space.gutter)
    .padding(.top, Space.s3)
    VStack(alignment: .leading, spacing: Space.s2) {
      ForEach(Sentence.dareFamilies, id: \.name) { family in
        VStack(alignment: .leading, spacing: 2) {
          Eyebrow(family.name)
          Text(family.line).font(.detail).foregroundStyle(Palette.inkMuted)
        }
        .padding(.top, Space.s5)
        .id("dares-\(family.name)")
        ForEach(family.dares, id: \.self) { ideaRow($0) }
      }
    }
  }

  /// One ready-made sentence or dare: tap to pick it, again to let it go.
  private func ideaRow(_ idea: String) -> some View {
    Button {
      ownFocused = false
      say = say == idea ? "" : idea
      picks += 1
    } label: {
      Text(idea).font(say == idea ? .bodyStrong : .bodyText).padding(.horizontal, Space.s4).frame(minHeight: 52, alignment: .leading)
    }
    .buttonStyle(LipCardStyle(picked: say == idea))
    .accessibilityAddTraits(say == idea ? .isSelected : [])
  }

  /// A kind of mission; `note` is a second, quiet line under its name (a free user's weekly dare).
  private func kindCard(_ emoji: String, _ title: String, picked: Bool, note: String? = nil, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: Space.s2) {
        Text(emoji).font(.system(size: 30))
        VStack(alignment: .leading, spacing: 0) {
          Text(title).font(.bodyStrong)
          // Its own weight: a picked card makes its words heavy, the note stays quiet.
          if let note { Text(note).font(.detail).fontWeight(.semibold).foregroundStyle(Palette.inkMuted) }
        }
      }
      .padding(Space.s4)
      .frame(maxHeight: .infinity, alignment: .top)
    }
    .buttonStyle(LipCardStyle(picked: picked))
    .accessibilityAddTraits(picked ? .isSelected : [])
  }

  /// Free, this week's dare already sent: when the next one comes, behind a yellow lock.
  private var lockedDareCard: some View {
    Button {
      plusSheet = true
    } label: {
      VStack(alignment: .leading, spacing: Space.s2) {
        Text("💃").font(.system(size: 30)).opacity(0.5)
        VStack(alignment: .leading, spacing: 0) {
          Text("Do a dare").font(.bodyStrong).foregroundStyle(Palette.inkMuted)
          Text("Free again \(DareWeek.back())").font(.detail).foregroundStyle(Palette.inkMuted)
        }
      }
      .padding(Space.s4)
      .frame(maxHeight: .infinity, alignment: .top)
    }
    .buttonStyle(LipCardStyle())
    .overlay(alignment: .topTrailing) { PlusLock(size: 32).offset(x: 10, y: -10) }
    .accessibilityLabel("Do a dare, Plus. Free again \(DareWeek.back()).")
  }

  private func setDare(_ value: Bool) {
    guard dare != value else { return }
    picks += 1
    // Another kind of mission: a sentence doesn't carry over as a dare, or the other way round. One move for the
    // whole page (the lead gains or loses a line), so nothing below jumps.
    withAnimation(Motion.moves ? .move : nil) {
      dare = value
      say = ""
      own = ""
    }
  }

  // 4 · What they get

  @ViewBuilder private func reviewStep(_ morning: Clock.Morning) -> some View {
    let at = fireAt.map { Clock.time($0, in: zone) } ?? ""
    let yours = fireAt.map { Clock.sameClock(as: zone) ? "" : " That's \(Clock.time($0)) for you." } ?? ""
    title("\(day(morning).prefix(1).uppercased() + day(morning).dropFirst()) at \(at).\(yours)") {
      Words("\(name) wakes up to")
      if let voice {
        voiceChip(voice)
      } else if let sound {
        Chip { Text("\(sound.emoji) \(sound.name)") }
      }
    }
    VStack(alignment: .leading, spacing: 0) {
      if voice != nil, let sound {
        Button { advance(to: .sound) } label: {
          HStack(spacing: Space.s3) {
            Eyebrow("Over", color: Palette.sunriseText)
            Text("\(sound.emoji) \(sound.name)")
              .font(.bodyStrong)
              .foregroundStyle(Palette.ink)
              .padding(.horizontal, Space.s4)
              .frame(height: 40)
              .lipped(
                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous), fill: Palette.surface, stroke: Palette.lineControl,
                lip: Palette.lineControl)
          }
        }
        .buttonStyle(Pressable())
        .padding(.bottom, Space.s4)
      }
      Button { advance(to: .mission) } label: {
        VStack(alignment: .leading, spacing: Space.s1) {
          if cleanSay.isEmpty {
            Eyebrow("No mission", color: Palette.sunriseText)
            Text("Stop ends it. Add a sentence or a dare?").font(.bodyStrong).foregroundStyle(Palette.ink)
          } else {
            HStack(spacing: 6) {
              Image(systemName: dare ? "video.fill" : "keyboard").font(.system(size: 13, weight: .bold))
              Eyebrow(dare ? "They do this on camera" : "They type", color: Palette.sunriseText)
            }
            .foregroundStyle(Palette.sunriseText)
            Text(cleanSay).font(.titleText).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
            Text(dare ? "8 seconds. You get the clip." : "Until they do, it rings every 3 minutes.")
              .font(.detail)
              .foregroundStyle(Palette.inkMuted)
              .padding(.top, Space.s1)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(Pressable())
    }
    .padding(Space.s6)
    .background(Palette.sunriseSoft, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    .padding(.top, Space.s6)
    if let problem { ErrorLine(problem) }
  }

  // MARK: The button, where the thumb is

  @ViewBuilder private var footer: some View {
    VStack(spacing: Space.s2) {
      switch step {
      case .voice:
        Button("Next") { advance(to: .sound) }
          .buttonStyle(LipButtonStyle())
          .disabled(voice == nil || recorder.isRecording)
        if voice == nil, !recorder.isRecording {
          Button("Skip: use a sound only") { advance(to: .sound) }.buttonStyle(LipButtonStyle(kind: .ghost))
        }
      case .sound:
        Button("Next") { advance(to: .mission) }.buttonStyle(LipButtonStyle()).disabled(voice == nil && sound == nil)
      case .mission:
        Button("Next") {
          ownFocused = false
          advance(to: .review)
        }
        .buttonStyle(LipButtonStyle())
      case .review:
        Text("\(name) won't know until it rings.").font(.detail).foregroundStyle(Palette.inkMuted)
        Button(sending ? "Sending…" : "Send to \(name)") { send() }
          .buttonStyle(LipButtonStyle())
          .disabled((voice == nil && sound == nil) || sending)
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

  /// To another step. The direction is set first, so the step leaving slides the right way too.
  private func advance(to next: Step) {
    player?.stop()
    playing = nil
    forward = next.rawValue > step.rawValue
    Task { @MainActor in step = next }
  }

  // MARK: Actions

  private func startRecording() {
    saturation = 0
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

  /// Plays a voice or a sound, or stops it if it's the one playing.
  private func play(_ url: URL) {
    if playing == url {
      player?.stop()
      playing = nil
      return
    }
    player?.stop()  // one sound at a time: a new one, from a row or its ▶, silences the last
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
    playing = url
    let length = player?.duration ?? 0
    playingLength = length
    Task {
      try? await Task.sleep(for: .seconds(length + 0.1))
      if playing == url { playing = nil }
    }
  }

  private func send() {
    guard voice != nil || sound != nil, let at = fireAt else { return }
    // A saved dare or sound past what free covers: Plus, not a send.
    if dare && dareLocked || locked(sound) {
      plusSheet = true
      return
    }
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
        if dare { DareWeek.use() }
        sentAt = at
      } catch {
        problem = error.localizedDescription  // the voice and the mission stay: fix and send again
      }
      sending = false
    }
  }

  private func clock(_ seconds: TimeInterval) -> String {
    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
  }
}

// MARK: The end of the night, in the dark: a note slipped under a pillow

struct NightEnd: View {
  let partner: Person
  let fireAt: Date
  /// A new recording was kept on this phone.
  var savedNew = false
  let done: () -> Void

  var body: some View {
    let name = partner.name
    let zone = partner.timeZone
    let calendar = Calendar.current
    let when = calendar.isDateInTomorrow(fireAt) ? "tomorrow" : calendar.isDateInToday(fireAt) ? "today" : fireAt.formatted(.dateTime.weekday(.wide))
    VStack(spacing: 0) {
      Spacer()
      Text("🤫")
        .font(.system(size: 64))
        .frame(width: 128, height: 128)
        .background(Palette.violetSoft, in: Circle())
        .pop()
        .accessibilityHidden(true)
      Text("Sent. \(name) has no idea.")
        .font(.display)
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .padding(.top, Space.s8)
        .accessibilityAddTraits(.isHeader)
        .enter(1)
      Text("It rings \(when) at \(Clock.time(fireAt, in: zone))." + (Clock.sameClock(as: zone) ? "" : " That's \(Clock.time(fireAt)) for you."))
        .font(.bodyText)
        .foregroundStyle(Palette.inkMuted)
        .multilineTextAlignment(.center)
        .padding(.top, Space.s2)
        .enter(2)
      Spacer()
      Text(savedNew ? "Saved, to send again another night." : "Changed your mind? Record again any time before it rings.")
        .font(.detail)
        .foregroundStyle(Palette.inkMuted)
        .multilineTextAlignment(.center)
      Button("Done", action: done).buttonStyle(LipButtonStyle()).padding(.top, Space.s3)
    }
    .padding(.horizontal, Space.gutter)
    .padding(.bottom, Space.s4)
    .frame(maxWidth: .infinity)
    .background {
      ZStack {
        Palette.surface
        Stars()
      }
      .ignoresSafeArea()
    }
    .environment(\.colorScheme, .dark)
  }
}

// MARK: Send a saved one

/// Every alarm you made, newest first: your voice and the mission. Tap one and it's ready to send again.
struct SavedView: View {
  let model: AppModel
  let partner: Person
  let pick: (SavedAlarm) -> Void
  @State private var saved = SavedAlarms.shared
  @State private var player: AVAudioPlayer?
  @State private var playing: UUID?
  @State private var plusSheet = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HomeSentence {
          Words("Send")
          FaceChip(name: partner.name, face: model.partnerFace)
          Words("a saved one")
        }
        .padding(.top, Space.s6)
        let more = free ? saved.all.count - 1 : 0
        Lead(
          more > 0
            ? "Your last one is free. The other \(more) \(more == 1 ? "is" : "are") kept for you, with Plus."
            : "Every alarm you made, newest first. Tap one to send it again."
        )
        .padding(.top, Space.s2)
        VStack(alignment: .leading, spacing: Space.s3) {
          ForEach(Array(saved.all.enumerated()), id: \.element.id) { index, alarm in
            if more > 0, index == 0 { Eyebrow("Your last one · free") }
            if more > 0, index == 1 { Eyebrow("With Plus · \(more) more").padding(.top, Space.s3) }
            row(alarm, locked: more > 0 && index > 0)
          }
        }
        .padding(.top, Space.s6)
        Text("Kept on this phone only. Press and hold one to delete it.")
          .font(.detail)
          .foregroundStyle(Palette.inkMuted)
          .padding(.top, Space.s4)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.bottom, Space.s8)
    }
    .background(Palette.surface)
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if free && saved.all.count > 1 {
        Button("Try Plus free") { plusSheet = true }
          .buttonStyle(LipButtonStyle(kind: .yolk))
          .padding(.horizontal, Space.gutter)
          .padding(.top, Space.s3)
          .padding(.bottom, Space.s2)
          .background(Palette.surface)
      }
    }
    .sheet(isPresented: $plusSheet) { PlusSheet(model: model) }
  }

  private var free: Bool { !model.plus }

  private func row(_ alarm: SavedAlarm, locked: Bool) -> some View {
    let dare = alarm.dare == true
    return Button {
      player?.stop()
      if locked { plusSheet = true } else { pick(alarm) }
    } label: {
      HStack(spacing: Space.s4) {
        if locked {
          PlusLock(size: 44)
        } else {
          Button { play(alarm) } label: {
            PlayStop(playing: playing == alarm.id, length: alarm.duration, size: 44)
              .lipped(Circle(), fill: Palette.surface, stroke: Palette.lineControl, lip: Palette.lineControl)
          }
          .buttonStyle(Pressable())
          .accessibilityLabel(playing == alarm.id ? "Stop" : "Listen")
        }
        VStack(alignment: .leading, spacing: 2) {
          if alarm.say.isEmpty {
            Eyebrow("Your voice only", color: Palette.sunriseText)
          } else {
            HStack(spacing: 6) {
              Image(systemName: dare ? "video.fill" : "keyboard").font(.system(size: 12, weight: .bold))
              Eyebrow(dare ? "Dare" : "They type", color: Palette.sunriseText)
            }
            .foregroundStyle(Palette.sunriseText)
            Text(alarm.say).font(.bodyStrong).multilineTextAlignment(.leading)
          }
          Text("\(Duration.seconds(alarm.duration.rounded()).formatted(.time(pattern: .minuteSecond))) · \(alarm.created.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))")
            .font(.detail)
            .monospacedDigit()
            .foregroundStyle(Palette.inkMuted)
        }
        Spacer(minLength: 0)
      }
      .padding(Space.s4)
    }
    .buttonStyle(LipCardStyle())
    .contextMenu {
      Button("Delete", systemImage: "trash", role: .destructive) { saved.delete(alarm) }
    }
  }

  private func play(_ alarm: SavedAlarm) {
    if playing == alarm.id {
      player?.stop()
      playing = nil
      return
    }
    player?.stop()  // one at a time
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: SavedAlarms.shared.url(of: alarm))
    player?.play()
    playing = alarm.id
    let length = alarm.duration
    Task {
      try? await Task.sleep(for: .seconds(length + 0.1))
      if playing == alarm.id { playing = nil }
    }
  }
}

/// Free: one dare a week (Monday to Sunday), counted on this phone.
enum DareWeek {
  private static let key = "dareWeek"

  static func week(of date: Date, calendar: Calendar = Calendar(identifier: .iso8601)) -> String {
    let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
    return "\(c.yearForWeekOfYear ?? 0)-\(c.weekOfYear ?? 0)"
  }
  static var used: Bool { UserDefaults.standard.string(forKey: key) == week(of: .now) }
  static func use() { UserDefaults.standard.set(week(of: .now), forKey: key) }
  /// When a used one comes back: a new week starts on Monday, so on Sunday that's tomorrow.
  static func back(on date: Date = .now, calendar: Calendar = Calendar(identifier: .iso8601)) -> String {
    calendar.component(.weekday, from: date) == 1 ? "tomorrow" : "Monday"  // weekday 1 is Sunday
  }

  static func check() {
    var cal = Calendar(identifier: .iso8601)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let day = { (d: Int) in cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: 9))! }  // 7 Dec 2026 is a Monday
    assert(week(of: day(7), calendar: cal) == week(of: day(13), calendar: cal))  // Monday and Sunday: one week
    assert(week(of: day(13), calendar: cal) != week(of: day(14), calendar: cal))  // a new week on Monday
    assert(back(on: day(13), calendar: cal) == "tomorrow")  // Sunday
    assert(back(on: day(12), calendar: cal) == "Monday" && back(on: day(7), calendar: cal) == "Monday")  // Saturday, Monday
  }
}

/// Your take as bars: saturation squares them up as you drag (the same curve as the sound), the tops that hit the
/// ceiling turn red from Fried on, and playback fills them from the left.
private struct VoiceWave: View {
  let bars: [Float]
  let amount: Double
  /// How far it has played, 0 to 1; nil when it isn't playing.
  let progress: Double?

  var body: some View {
    let hot = amount >= 0.625  // Fried and up
    HStack(alignment: .center, spacing: 3) {
      ForEach(bars.indices, id: \.self) { i in
        let level = AlarmSound.driven(bars[i], amount: Float(amount))
        let played = progress.map { Double(i) / Double(bars.count) < $0 } ?? true
        Capsule()
          .fill(hot && level > 0.92 ? Palette.alarm : Palette.violet)
          .opacity(played ? 1 : 0.35)
          .frame(height: max(4, CGFloat(level) * 56))
          .frame(maxWidth: .infinity)
      }
    }
    .frame(height: 56)
    .animation(Motion.moves ? .move : nil, value: amount)
    .animation(.quick, value: hot)
    .accessibilityHidden(true)
  }
}
