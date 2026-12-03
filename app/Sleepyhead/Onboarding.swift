import AVFoundation
import SwiftUI

// The first run, in the order of the journey: name, (code), wake time, alarms, invite, the wait.

/// A scrolling screen with its main actions pinned at the bottom, above the keyboard.
struct Screen<Content: View, Footer: View>: View {
  @ViewBuilder var content: Content
  @ViewBuilder var footer: Footer

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) { content }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: 6) { footer }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Palette.ground)
    }
    .background(Palette.ground)
  }
}

/// A problem, said plainly, next to where it happened. Never colour alone: it carries an icon.
struct ErrorLine: View {
  let message: String
  init(_ message: String) { self.message = message }

  var body: some View {
    Label(message, systemImage: "exclamationmark.circle")
      .font(.subheadline.weight(.medium))
      .foregroundStyle(Palette.ink)
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
      .padding(.top, 12)
      .enter()
  }
}

struct Lead: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(.callout).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
  }
}

// MARK: Name

struct OnboardingView: View {
  let model: AppModel
  @State private var name = ""
  @State private var joining = false
  @State private var busy = false
  @State private var nudge = false
  /// Bars of the hero's voice card already "played": on first sight, the message plays once.
  @State private var played: Int? = UIAccessibility.isReduceMotionEnabled ? nil : 0
  @FocusState private var nameFocused: Bool

  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    NavigationStack {
      Screen {
        Wordmark().frame(minHeight: 44)
        // The first screen anyone sees arrives piece by piece. The buttons below never wait for it.
        hero.padding(.top, 16).enter(0)
        // One colour: the two lines already contrast in meaning, a grey first line read as disabled.
        Display("You snooze a buzzer.\nYou don't snooze them.", size: 34)
          .padding(.top, 24)
          .enter(1)
        // One idea. "Never later than this" waits on the wake-up screen, where that worry comes up.
        Text("Someone you love records your alarm and picks the minute it rings.")
          .font(.body)
          .foregroundStyle(Palette.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 12)
          .enter(2)

        Group {
          // 32 above: the pitch ends here, the form starts.
          Text("Your first name").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 32)
          TextField("First name", text: $name)
            .textContentType(.givenName)
            .submitLabel(.done)
            .focused($nameFocused)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(nameFocused ? Palette.violet : Palette.border, lineWidth: nameFocused ? 2 : 1))
            .animation(.press, value: nameFocused)
            .padding(.top, 8)
        }
        .enter(3)
        if nudge, trimmed.isEmpty {
          Text("Your first name first, so they know who's asking.")
            .font(.footnote)
            .foregroundStyle(Palette.secondary)
            .padding(.top, 6)
            .enter()
        }
        if let error = model.error { ErrorLine(error) }
      } footer: {
        Button(busy ? "One second…" : "Get started") {
          guard needName() else { return }
          busy = true
          Task {
            await model.pair(name: trimmed, code: nil)
            busy = false
          }
        }
        .buttonStyle(PillStyle())
        .disabled(busy)
        Button("I have a code") { if needName() { joining = true } }.buttonStyle(QuietStyle())
        Text("No account, no email. Unpair and it's all deleted.").font(.footnote).foregroundStyle(Palette.secondary)
      }
      .navigationDestination(isPresented: $joining) { JoinCodeView(model: model, name: trimmed) }
    }
  }

  private func needName() -> Bool {
    if trimmed.isEmpty {
      nudge = true
      nameFocused = true
      return false
    }
    return true
  }

  /// The product in one picture: their voice, pinned on your sleepy face.
  private var hero: some View {
    // Two eyes just opening (an AI-made selfie, design/faces/…-06-eyes, cropped), filling the whole card.
    Color.clear
      .frame(height: 224)
      .background { Image("HeroEyes").resizable().scaledToFill() }
      .overlay(alignment: .topLeading) { VoiceCard(name: "Sam", caption: "0:12", played: played, compact: true).padding(12) }
      .clipShape(RoundedRectangle(cornerRadius: 28))
      .task {
        guard played != nil else { return }
        try? await Task.sleep(for: .milliseconds(500))
        for bar in 1...12 {
          played = bar
          try? await Task.sleep(for: .milliseconds(120))
        }
      }
    .accessibilityElement()
    .accessibilityLabel("Their voice, playing over your sleepy face")
  }
}

// MARK: Code (whoever joins)

struct JoinCodeView: View {
  let model: AppModel
  let name: String
  @State private var code = ""
  @State private var busy = false
  @State private var misses = 0
  @FocusState private var focused: Bool
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Screen {
      Display("Type the code they sent you.", size: 38).padding(.top, 12)
      Lead("Six letters, in the message that brought you here.").padding(.top, 12)

      ZStack {
        // The real field sits under the tiles: it takes the typing, the tiles show it.
        TextField("", text: $code)
          .focused($focused)
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
          .keyboardType(.asciiCapable)
          .foregroundStyle(.clear)
          .tint(.clear)
          .accessibilityLabel("Their six-letter code")
          .onChange(of: code) { _, new in
            let clean = String(new.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
            if clean != new { code = clean }
            model.error = nil
          }
        HStack(spacing: 8) {
          ForEach(0..<6, id: \.self) { index in
            let letter = index < code.count ? String(Array(code)[index]) : ""
            Text(letter)
              .font(.system(size: 34, weight: .semibold, design: .rounded))
              .foregroundStyle(Palette.ink)
              .frame(maxWidth: .infinity, minHeight: 72)
              .background(Palette.ground, in: RoundedRectangle(cornerRadius: 18))
              .overlay(
                RoundedRectangle(cornerRadius: 18)
                  .stroke(index == code.count && focused ? Palette.violet : Palette.ink.opacity(letter.isEmpty ? 0.25 : 1), lineWidth: 2))
          }
        }
        .animation(.press, value: code)
        .animation(.press, value: focused)
        // A wrong code shakes its head, the way the passcode screen does.
        .phaseAnimator(UIAccessibility.isReduceMotionEnabled ? [CGFloat(0)] : [0, -9, 8, -6, 4], trigger: misses) { tiles, x in
          tiles.offset(x: x)
        } animation: { _ in
          .linear(duration: 0.06)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
      .onTapGesture { focused = true }
      .padding(.top, 30)
      .onChange(of: model.error) { _, error in if error != nil { misses += 1 } }
      .sensoryFeedback(.error, trigger: misses)

      if let error = model.error { ErrorLine(error) }
    } footer: {
      Button(busy ? "Joining…" : "Join") {
        busy = true
        Task {
          await model.pair(name: name, code: code)
          busy = false
        }
      }
      .buttonStyle(PillStyle())
      .disabled(code.count != 6 || busy)
      Button("I don't have a code") { dismiss() }.buttonStyle(QuietStyle())
    }
    .onAppear {
      model.error = nil
      focused = true
    }
  }
}

// MARK: Wake time

struct WakeTimeView: View {
  let model: AppModel
  @State private var latest = Clock.date(forMinute: 390)
  @State private var busy = false

  /// They pick a minute in the half hour before the time you must be up.
  private var window: Window {
    let end = Clock.minute(of: latest)
    return Window(start: max(0, end - 30), end: end)
  }

  var body: some View {
    Screen {
      Display("When do you need to be up\(model.state.map { ", \($0.me.name)" } ?? "")?", size: 38).padding(.top, 24)
      Lead("They'll pick a secret minute in the half hour before. Never later than this.").padding(.top, 12)

      DatePicker("The latest you can get up", selection: $latest, displayedComponents: .hourAndMinute)
        .datePickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .padding(.top, 12)

      Label {
        Text("Rings between \(Text(Clock.time(minute: window.start, in: .current)).bold()) and \(Text(Clock.time(minute: window.end, in: .current)).bold()), your time")
      } icon: {
        Image(systemName: "alarm").foregroundStyle(Palette.violet)
      }
      .font(.subheadline)
      .monospacedDigit()
      .foregroundStyle(Palette.ink)
      .contentTransition(.numericText())
      .animation(.settle, value: window)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
      .frame(maxWidth: .infinity)
      .padding(.top, 8)
      if let error = model.error { ErrorLine(error) }
    } footer: {
      Button(busy ? "Saving…" : "Next") {
        busy = true
        Task {
          await model.setWindow(window)
          busy = false
          if model.error == nil { model.finishWakeTime() }
        }
      }
      .buttonStyle(PillStyle())
      .disabled(busy)
    }
    .task {
      if let end = model.state?.me.window.end { latest = Clock.date(forMinute: end) }
    }
  }
}

// MARK: Alarms, asked with their reason

struct AllowAlarmsView: View {
  let model: AppModel
  @State private var busy = false

  var body: some View {
    Screen {
      CircleIcon(symbol: "chevron.left", label: "Back to your wake time") { model.advance(to: .wakeTime) }
      lockScreenPreview.padding(.top, 14)
      Display("So their voice can wake you, even on silent.", size: 32).padding(.top, 24)
      Lead("iOS asks next. These are real alarms, like the Clock app's, and you can always stop them.").padding(.top, 12)
    } footer: {
      Button(busy ? "One second…" : "Allow alarms") {
        busy = true
        Task {
          await model.askAlarms()
          busy = false
          model.finishAlarms()
        }
      }
      .buttonStyle(PillStyle())
      .disabled(busy)
      Text("Without this, nothing rings. Not even your backup.")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.ink)
        .padding(.top, 6)
      Button("Set it up later") { model.finishAlarms() }.buttonStyle(QuietStyle(muted: true))
    }
  }

  /// What tomorrow looks like, so the permission has a picture.
  private var lockScreenPreview: some View {
    let partner = model.state?.partner?.name
    return VStack(spacing: 0) {
      Text("Tomorrow").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
      Text(Clock.time(minute: max(0, (model.state?.me.window.end ?? 390) - 13), in: .current))
        .font(.system(size: 56, weight: .bold))
        .foregroundStyle(.white)
      VStack(spacing: 12) {
        HStack(spacing: 10) {
          Image("HeyIcon").resizable().frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 8))
          VStack(alignment: .leading, spacing: 1) {
            Text(partner.map { "\($0) says hey" } ?? "Hey sleepyhead").font(.subheadline.weight(.bold)).foregroundStyle(.white)
            Text("Alarm").font(.footnote).foregroundStyle(.white.opacity(0.7))
          }
          Spacer()
          Image(systemName: "bell.slash").foregroundStyle(.white.opacity(0.7))
        }
        HStack(spacing: 8) {
          Text("Reply").frame(maxWidth: .infinity, minHeight: 40).background(Palette.ringTint, in: Capsule())
          Text("Stop").frame(maxWidth: .infinity, minHeight: 40).background(Color(hex: 0x48484A), in: Capsule())
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.white)
      }
      .padding(14)
      .background(Color(hex: 0x3C3A46), in: RoundedRectangle(cornerRadius: 22))
      .padding(.top, 18)
    }
    .padding(.horizontal, 18)
    .padding(.top, 22)
    .padding(.bottom, 18)
    .frame(maxWidth: .infinity)
    .background(
      LinearGradient(colors: [Color(hex: 0x2A2346), Color(hex: 0x0E0B17)], startPoint: .top, endPoint: .bottom),
      in: RoundedRectangle(cornerRadius: 30)
    )
    .overlay(RoundedRectangle(cornerRadius: 30).stroke(.white.opacity(0.1)))  // keeps its edge on a dark ground
    .accessibilityElement()
    .accessibilityLabel("A preview of your alarm ringing on the lock screen while the phone is on silent, with Reply and Stop")
  }
}

// MARK: Invite

enum Invite {
  /// Added to the message once the app is live on the App Store.
  static let appStoreLink: String? = nil

  static func message(code: String) -> String {
    let base = "Wake me up tomorrow? Get Hey Sleepyhead and use my code \(code)"
    return appStoreLink.map { "\(base)\n\($0)" } ?? base
  }
}

/// The system share sheet, with a callback once it closes.
struct ActivitySheet: UIViewControllerRepresentable {
  let text: String
  var finished: @MainActor (Bool) -> Void = { _ in }

  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    let finished = finished
    controller.completionWithItemsHandler = { _, completed, _, _ in
      Task { @MainActor in finished(completed) }
    }
    return controller
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct InviteView: View {
  let model: AppModel
  let code: String
  @State private var sharing = false

  var body: some View {
    Screen {
      CircleIcon(symbol: "chevron.left", label: "Back to alarms") { model.advance(to: .alarms) }
      Display("Who's waking you up?", size: 40).padding(.top, 20)
      Lead("Send them this. One person, the one whose voice gets you out of bed.").padding(.top, 12)

      VStack(alignment: .trailing, spacing: 10) {
        Text("What they'll get")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Palette.secondary)
          .frame(maxWidth: .infinity)
        Text("Wake me up tomorrow? Get Hey Sleepyhead and use my code \(Text(code).bold())")
          .font(.callout)
          .foregroundStyle(Palette.onViolet)
          .padding(.horizontal, 14)
          .padding(.vertical, 12)
          .background(
            Palette.violet,
            in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20)
          )
          .frame(maxWidth: 270, alignment: .trailing)
      }
      .padding(18)
      .frame(maxWidth: .infinity)
      .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 26))
      .padding(.top, 26)
      .accessibilityElement(children: .combine)

      HStack {
        Text("Your code").font(.subheadline).foregroundStyle(Palette.secondary)
        Spacer()
        Text(code)
          .font(.system(.title, design: .rounded, weight: .semibold))
          .kerning(3)
          .foregroundStyle(Palette.violetText)
          .textSelection(.enabled)
      }
      .padding(.horizontal, 4)
      .padding(.top, 20)
    } footer: {
      Button {
        sharing = true
      } label: {
        Label("Send the invite", systemImage: "square.and.arrow.up")
      }
      .buttonStyle(PillStyle())
      Button("Copy the code") {
        UIPasteboard.general.string = code
        model.advance(to: .done)
      }
      .buttonStyle(QuietStyle())
    }
    .sheet(isPresented: $sharing) {
      ActivitySheet(text: Invite.message(code: code)) { sent in
        sharing = false
        if sent { model.advance(to: .done) }
      }
      .presentationDetents([.medium, .large])
    }
  }
}

// MARK: The wait

struct WaitingView: View {
  let model: AppModel
  let code: String
  @State private var sharing = false
  @State private var confirmCancel = false
  @State private var player: AVAudioPlayer?

  var body: some View {
    Screen {
      Wordmark().frame(minHeight: 44)
      HStack(spacing: 10) {
        Circle().fill(Palette.violet).frame(width: 10, height: 10)
          .background {
            if UIAccessibility.isReduceMotionEnabled {
              Circle().fill(Palette.violet.opacity(0.2)).scaleEffect(2.6)
            } else {
              // The halo breathes out while the app listens for them.
              Circle().fill(Palette.violet)
                .phaseAnimator([false, true]) { halo, out in
                  halo.scaleEffect(out ? 3 : 1).opacity(out ? 0 : 0.4)
                } animation: { out in
                  out ? .easeOut(duration: 1.6) : .linear(duration: 0.01)
                }
            }
          }
        Text("Invite sent · code \(code)").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary)
      }
      .padding(.top, 18)
      Display("Now we wait for them.", size: 40).padding(.top, 10)
      if model.alarms == .authorized {
        Text("Until they record, your backup rings at \(Text(backup).bold()) with a normal tone. Never a silent morning.")
          .font(.callout)
          .foregroundStyle(Palette.ink)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 12)
      } else {
        // No promise the phone can't keep.
        AlarmsOffCard(model: model).padding(.top, 16)
      }

      VStack(alignment: .leading, spacing: 4) {
        Text("Hear what it sounds like").font(.headline).foregroundStyle(Palette.ink)
        Text("A sample voice alarm, at your phone's volume.").font(.subheadline).foregroundStyle(Palette.secondary)
        HStack(spacing: 12) {
          Button {
            playSample()
          } label: {
            Image(systemName: "play.fill")
              .foregroundStyle(Palette.onViolet)
              .frame(width: 48, height: 48)
              .background(Palette.violet, in: Circle())
          }
          .buttonStyle(Pressable(scale: 0.93))
          .accessibilityLabel("Play the sample alarm")
          Bars(maxHeight: 38)
          Spacer(minLength: 0)
        }
        .padding(.top, 10)
      }
      .padding(18)
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.border))
      .padding(.top, 22)

      if model.notifications == .notDetermined, model.alarms == .authorized {  // one ask at a time
        HStack(spacing: 14) {
          Image(systemName: "bell").font(.title3).foregroundStyle(Palette.violet)
          VStack(alignment: .leading, spacing: 3) {
            Text("Tell me when they join").font(.headline).foregroundStyle(Palette.ink)
            Text("And when they record. Nothing else.").font(.subheadline).foregroundStyle(Palette.secondary)
          }
          Spacer(minLength: 0)
          Button("Turn on") { Task { await model.askNotifications() } }.buttonStyle(SmallPillStyle())
        }
        .padding(.vertical, 14)
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.border))
        .padding(.top, 12)
      }
    } footer: {
      Button("Send the invite again") { sharing = true }.buttonStyle(PillStyle(prominent: false))
      Button("Cancel this pair") { confirmCancel = true }.buttonStyle(QuietStyle(muted: true))
    }
    .sheet(isPresented: $sharing) {
      ActivitySheet(text: Invite.message(code: code)) { _ in sharing = false }
        .presentationDetents([.medium, .large])
    }
    .confirmationDialog("Cancel this pair?", isPresented: $confirmCancel, titleVisibility: .visible) {
      Button("Cancel and delete", role: .destructive) { Task { await model.unpair() } }
    } message: {
      Text("The code stops working and you start over.")
    }
    .task {
      // The screen moves on by itself the moment they join.
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(4))
        await model.refresh()
      }
    }
  }

  private var backup: String { Clock.time(minute: model.state?.me.window.end ?? 390, in: .current) }

  private func playSample() {
    guard let url = Bundle.main.url(forResource: "Sample", withExtension: "caf") else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
  }
}
