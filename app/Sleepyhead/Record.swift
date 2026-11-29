import AVFoundation
import SwiftUI

// Recording their alarm, one job at a time: speak, then pick the minute, then the ending.

struct RecordFlow: View {
  let model: AppModel
  let partner: Person
  @State private var recorder = VoiceRecorder()
  @State private var phase = Phase.speaking
  @State private var minute = 0.0
  @State private var sending = false
  @State private var problem: String?
  @State private var micDenied = false
  @State private var rolls = 0
  /// The sentence they'll have to type before their alarm stops coming back. Empty: Stop just stops.
  @State private var say = ""
  @FocusState private var sayFocused: Bool
  @Environment(\.dismiss) private var dismiss

  private enum Phase: Equatable { case speaking, picking, sent(Date) }

  private var name: String { partner.name }
  private var cleanSay: String { say.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var fireAt: Date { Clock.next(Int(minute), in: partner.timeZone) }

  var body: some View {
    ZStack {
      switch phase {
      case .speaking: speaking.transition(.step)
      case .picking: picking.transition(.step)
      case .sent(let at): NightEnd(model: model, partner: partner, fireAt: at, say: cleanSay) { dismiss() }.transition(.step)
      }
    }
    .animation(.settle, value: phase)
    .sensoryFeedback(trigger: phase) { _, new in
      switch new {
      case .speaking: nil
      case .picking: .impact(weight: .light)
      case .sent: .success
      }
    }
    .sensoryFeedback(.error, trigger: problem) { _, new in new != nil }
    .background(Palette.ground)
    .onAppear {
      minute = Double(Int.random(in: partner.window.start...max(partner.window.start, partner.window.end)))
      start()
    }
    .onChange(of: recorder.isRecording) { _, recording in
      // Also covers the recorder stopping on its own at 30 seconds.
      if !recording, recorder.recorded != nil, phase == .speaking { phase = .picking }
    }
    .onChange(of: recorder.failed) { _, failed in
      if failed { problem = ApiError(code: "empty_recording").localizedDescription }
    }
  }

  private func start() {
    problem = nil
    phase = .speaking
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

  private var topBar: some View {
    HStack {
      CircleIcon(symbol: "xmark", label: "Cancel") {
        if recorder.isRecording { try? recorder.stop() }
        dismiss()
      }
      Spacer()
      Text("\(name)'s alarm").font(.headline).foregroundStyle(Palette.ink)
      Spacer()
      Color.clear.frame(width: 44, height: 44)
    }
  }

  // MARK: 1 · Speak. Nothing else on screen.

  private var speaking: some View {
    VStack(alignment: .leading, spacing: 0) {
      topBar
      Spacer()
      if let problem {
        ErrorLine(problem)
        if micDenied {
          Button("Open Settings") { AppModel.openSettings() }.buttonStyle(SmallPillStyle()).padding(.top, 12)
        } else {
          Button("Try again") { start() }.buttonStyle(SmallPillStyle()).padding(.top, 12)
        }
      } else {
        HStack(spacing: 10) {
          // Red only once the microphone is really live.
          if recorder.isRecording { LiveDot() } else { Circle().fill(Palette.border).frame(width: 10, height: 10) }
          Text(recorder.isRecording ? "Recording" : "Getting the microphone ready…")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(recorder.isRecording ? Palette.liveText : Palette.secondary)
            .contentTransition(.opacity)
        }
        .animation(.settle, value: recorder.isRecording)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Text(clock(recorder.elapsed))
            .font(.system(size: 96, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
          Text("of \(clock(VoiceRecorder.maxSeconds))").font(.body).foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
        Bars(levels: recorder.levels.isEmpty ? [0.06] : recorder.levels, maxHeight: 72)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 24)
        Lead("Say something that gets \(name) out of bed. It plays loud.").padding(.top, 24)
      }
      Spacer()
      if problem == nil {
        VStack(spacing: 12) {
          Button {
            do { try recorder.stop() } catch { problem = error.localizedDescription }
          } label: {
            Ball(stop: true)
          }
          .buttonStyle(Pressable(scale: 0.93, bouncy: true))
          .accessibilityLabel("Stop recording")
          Text("Tap to stop").font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity)
      }
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 20)
  }

  // MARK: 2 · Pick the minute. Send sits under the thumb.

  private var picking: some View {
    let window = partner.window
    let zone = partner.timeZone
    return Screen {
      topBar
      HStack(spacing: 12) {
        Button {
          recorder.play()
        } label: {
          Image(systemName: "play.fill")
            .foregroundStyle(Palette.onViolet)
            .frame(width: 48, height: 48)
            .background(Palette.violet, in: Circle())
        }
        .buttonStyle(Pressable(scale: 0.93))
        .accessibilityLabel("Listen to your recording")
        Bars(maxHeight: 36)
        Spacer(minLength: 0)
        Text(clock(recorder.duration)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.secondary)
        Button("Redo") { start() }.buttonStyle(QuietStyle())
      }
      .padding(.vertical, 10)
      .padding(.leading, 12)
      .padding(.trailing, 6)
      .overlay(RoundedRectangle(cornerRadius: 24).stroke(Palette.border))
      .padding(.top, 18)

      Display("When should it ring?", size: 30).padding(.top, 30)
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(Clock.time(fireAt, in: zone))
          .font(.system(size: 76, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(Palette.violetText)
          .minimumScaleFactor(0.5)
          .lineLimit(1)
          .contentTransition(.numericText())
        if !Clock.sameClock(as: zone) {
          Text("\(name)'s time\n\(Clock.time(fireAt)) for you").font(.subheadline).foregroundStyle(Palette.secondary)
        }
      }
      .padding(.top, 10)

      if window.end > window.start {
        Slider(value: $minute, in: Double(window.start)...Double(window.end), step: 1) {
          Text("The minute \(name)'s alarm rings")
        } minimumValueLabel: {
          Text(Clock.time(minute: window.start, in: zone)).font(.footnote).foregroundStyle(Palette.secondary)
        } maximumValueLabel: {
          Text(Clock.time(minute: window.end, in: zone)).font(.footnote).foregroundStyle(Palette.secondary)
        }
        .tint(Palette.violet)
        .accessibilityValue(Clock.time(fireAt, in: zone))
        .sensoryFeedback(.selection, trigger: Int(minute))  // one tick per minute, like a dial
        .padding(.top, 14)

        Button {
          rolls += 1
          withAnimation(.settle) { minute = Double(Int.random(in: window.start...window.end)) }
        } label: {
          Label {
            Text("Surprise me")
          } icon: {
            Image(systemName: "dice").symbolEffect(.wiggle, value: rolls)
          }
        }
        .buttonStyle(SmallPillStyle(prominent: false))
        .padding(.top, 14)
      }

      Display("Make \(name) type it.", size: 28).padding(.top, 28)
      Lead("Until \(name) types this, the alarm comes back every 3 minutes. Leave it empty and Stop just stops.")
        .padding(.top, 6)
      HStack(spacing: 10) {
        TextField("I'm up, I promise", text: $say)
          .focused($sayFocused)
          .submitLabel(.done)
          .font(.body.weight(.semibold))
          .accessibilityLabel("A sentence \(name) has to type to stop the alarm. Optional.")
        Text("\(say.count) of 60").font(.footnote).monospacedDigit().foregroundStyle(Palette.secondary)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 54)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(sayFocused ? Palette.violet : Palette.border, lineWidth: sayFocused ? 2 : 1))
      .animation(.press, value: sayFocused)
      .onChange(of: say) { _, now in if now.count > 60 { say = String(now.prefix(60)) } }
      .padding(.top, 12)
      if let problem { ErrorLine(problem) }
    } footer: {
      Text("\(name) won't know until it rings.").font(.subheadline).foregroundStyle(Palette.secondary)
      Button(sending ? "Sending…" : "Send to \(name)") { send() }
        .buttonStyle(PillStyle())
        .disabled(sending)
    }
  }

  private func send() {
    guard let voice = recorder.recorded else { return }
    let at = fireAt
    sending = true
    problem = nil
    Task {
      do {
        try await model.send(voice: voice, at: at, say: cleanSay)
        phase = .sent(at)
      } catch {
        // The recording stays: fix the minute or the connection and send again.
        problem = error.localizedDescription
      }
      sending = false
    }
  }

  private func clock(_ seconds: TimeInterval) -> String {
    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
  }
}

// MARK: 3 · The ending, and one ask for tomorrow

struct NightEnd: View {
  let model: AppModel
  let partner: Person
  let fireAt: Date
  var say = ""
  let done: () -> Void

  var body: some View {
    let name = partner.name
    let zone = partner.timeZone
    Screen {
      CheckBadge().padding(.top, 40).accessibilityLabel("Sent")
      Display(Text("\(name) wakes up to you at \(Text(Clock.time(fireAt, in: zone)).foregroundStyle(Palette.violetText))."))
        .padding(.top, 22)
      Text("\(name) has no idea.")
        .font(.system(.title2, design: .rounded, weight: .medium))
        .foregroundStyle(Palette.secondary)
        .padding(.top, 10)
      Lead(
        (say.isEmpty ? "" : "And has to type “\(say)” to make it stop. ")
          + (Clock.sameClock(as: zone) ? "" : "That's \(Clock.time(fireAt)) for you. ")
          + "Changed your mind? Record again any time before it rings."
      )
      .padding(.top, 8)

      // One ask at most, the one that matters most for tomorrow morning.
      if model.alarms != .authorized {
        askCard(
          symbol: "bell", title: "Now your side.",
          detail: "\(name) can wake you too. Allow alarms so their voice rings, even on silent. Without this, nothing rings on your phone.",
          action: model.alarms == .notDetermined ? "Allow alarms" : "Open Settings"
        ) {
          if model.alarms == .notDetermined { await model.askAlarms() } else { AppModel.openSettings() }
        }
      } else if model.camera == .notDetermined {
        askCard(
          symbol: "video", title: "When it's your morning",
          detail: "You can answer \(name) on camera, half asleep. Only \(name) sees it. Allow the camera now so the morning has no pop-up.",
          action: "Allow camera"
        ) { await model.askCamera() }
      }
    } footer: {
      Button("Done", action: done).buttonStyle(PillStyle(prominent: false))
    }
  }

  private func askCard(symbol: String, title: String, detail: String, action: String, run: @escaping () async -> Void) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 14) {
        Image(systemName: symbol)
          .font(.title3)
          .foregroundStyle(Palette.violet)
          .frame(width: 44, height: 44)
          .background(Palette.lavender, in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.headline).foregroundStyle(Palette.ink)
          Text(detail).font(.subheadline).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      Button {
        Task { await run() }
      } label: {
        Text(action)
          .font(.callout.weight(.bold))
          .foregroundStyle(Palette.onViolet)
          .frame(maxWidth: .infinity, minHeight: 48)
          .background(Palette.violet, in: Capsule())
      }
      .buttonStyle(Pressable())
    }
    .padding(18)
    .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.border))
    .padding(.top, 26)
  }
}
