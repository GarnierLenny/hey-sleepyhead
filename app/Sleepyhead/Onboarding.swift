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

// MARK: Before the pair: welcome, name, permissions, then start or join

/// Four screens, one idea each (design canvas, page "Onboarding, step by step"). Everyone takes the same three
/// steps; the pair is made at the end: after the paywall for whoever starts it, after the code for whoever joins.
/// The wake-up time isn't asked here: it's the first card on Home, and nothing rings until it's set.
struct OnboardingView: View {
  let model: AppModel
  enum Step: Hashable { case name, permissions, choose, paywall, code }
  @State private var path: [Step] = []
  @State private var name = ""
  /// Bars of the hero's voice card already "played": on first sight, the message plays once.
  @State private var played: Int? = UIAccessibility.isReduceMotionEnabled ? nil : 0

  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    // Read here, in the body: the destinations below are rebuilt whenever it changes. Read inside their closure
    // only, it stayed at its first value ("Last thing, .").
    let entered = trimmed
    NavigationStack(path: $path) {
      welcome
        .navigationDestination(for: Step.self) { step in
          switch step {
          case .name: NameStep(name: $name) { path.append(.permissions) }
          case .permissions: PermissionsStep(model: model) { path.append(.choose) }
          case .choose: ChooseStep(name: entered, start: { path.append(.paywall) }, join: { path.append(.code) })
          case .paywall: PaywallView(model: model, back: { path.removeLast() }) { await model.pair(name: entered, code: nil) }
          case .code: JoinCodeView(model: model, name: entered)
          }
        }
    }
  }

  /// Only the pitch: the picture, the line, one button.
  private var welcome: some View {
    Screen {
      Wordmark().frame(minHeight: 44)
      // The first screen anyone sees arrives piece by piece. The button below never waits for it.
      hero.padding(.top, 16).enter(0)
      Display("You snooze a buzzer.\nYou don't snooze them.", size: 34)
        .padding(.top, 24)
        .enter(1)
      Text("Someone you love records your alarm and picks the minute it rings.")
        .font(.body)
        .foregroundStyle(Palette.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)
        .enter(2)
    } footer: {
      Button("Get started") { path.append(.name) }.buttonStyle(PillStyle())
      // Whoever arrives from an invite looks for where the code goes.
      Text("Got a code from someone? You'll type it in a minute.")
        .font(.footnote)
        .foregroundStyle(Palette.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 6)
    }
    .toolbar(.hidden, for: .navigationBar)
  }

  /// The product in one picture: their voice, pinned on your sleepy face.
  private var hero: some View {
    // Two eyes just opening (an AI-made selfie, design/faces/…-06-eyes, cropped), filling the whole card.
    Color.clear
      .frame(height: 280)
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

/// Where you are in the three steps, in the navigation bar.
struct StepBar: View {
  let step: Int
  let of: Int

  var body: some View {
    HStack(spacing: 6) {
      ForEach(1...of, id: \.self) { index in
        Capsule().fill(index <= step ? Palette.violet : Palette.border).frame(height: 4)
      }
    }
    .frame(width: 180)
    .accessibilityElement()
    .accessibilityLabel("Step \(step) of \(of)")
  }
}

// MARK: 1 · Name

struct NameStep: View {
  @Binding var name: String
  let next: () -> Void
  @FocusState private var focused: Bool

  private var ready: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  var body: some View {
    Screen {
      Display("What's your first name?", size: 38).padding(.top, 12)
      Lead("So your person knows it's you. No account, no email.").padding(.top, 12)
      Text("Your first name").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 32)
      TextField("First name", text: $name)
        .textContentType(.givenName)
        .submitLabel(.continue)
        .focused($focused)
        .font(.title3.weight(.semibold))
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(focused ? Palette.violet : Palette.border, lineWidth: focused ? 2 : 1))
        .animation(.press, value: focused)
        .padding(.top, 8)
        .onSubmit { if ready { next() } }
    } footer: {
      Button("Continue", action: next).buttonStyle(PillStyle()).disabled(!ready)
    }
    .toolbar { ToolbarItem(placement: .principal) { StepBar(step: 1, of: 3) } }
    .task {
      // The screen is still sliding in: asking for the keyboard too early gets ignored.
      try? await Task.sleep(for: .milliseconds(400))
      focused = true
    }
  }
}

// MARK: 2 · Permissions, each with its reason

struct PermissionsStep: View {
  let model: AppModel
  let next: () -> Void

  var body: some View {
    Screen {
      Display("Three things, so it works.", size: 38).padding(.top, 12)
      Lead("Allow them now, and 6 a.m. has no pop-ups.").padding(.top, 12)
      VStack(spacing: 10) {
        PermissionRow(
          symbol: "alarm", title: "Alarms", why: "So their voice rings, even on silent.",
          on: model.alarms == .authorized, denied: model.alarms == .denied
        ) { await model.askAlarms() }
        PermissionRow(
          symbol: "bell", title: "Notifications", why: "So their alarm reaches you while you sleep.",
          on: model.notifications == .authorized || model.notifications == .provisional, denied: model.notifications == .denied
        ) { await model.askNotifications() }
        PermissionRow(
          symbol: "video", title: "Camera", why: "So they see your face when you're up. Only they do.",
          on: model.camera == .authorized, denied: model.camera == .denied || model.camera == .restricted
        ) { await model.askCamera() }
      }
      .padding(.top, 28)
    } footer: {
      Button("Continue", action: next).buttonStyle(PillStyle())
      Text("Skip any of them. You can turn them on later in Settings.")
        .font(.footnote)
        .foregroundStyle(Palette.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 6)
    }
    .toolbar { ToolbarItem(placement: .principal) { StepBar(step: 2, of: 3) } }
    .task { await model.checkPermissions() }
  }
}

/// One permission: what it's for, and its own button. iOS asks on tap; the row then says On.
private struct PermissionRow: View {
  let symbol: String
  let title: String
  let why: String
  let on: Bool
  /// Refused once: only Settings can turn it on now.
  let denied: Bool
  let allow: () async -> Void
  @State private var asking = false

  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: symbol)
        .font(.system(size: 19, weight: .semibold))
        .foregroundStyle(Palette.violet)
        .frame(width: 44, height: 44)
        .background(Palette.ground, in: Circle())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
        Text(why).font(.subheadline).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      if on {
        Label("On", systemImage: "checkmark")
          .font(.subheadline.weight(.bold))
          .foregroundStyle(Color(hex: 0x1E7A46))
          .padding(.horizontal, 12)
          .frame(minHeight: 36)
          .background(Palette.ground, in: Capsule())
          .transition(.scale(scale: 0.9).combined(with: .opacity))
      } else if denied {
        Button("Settings") { AppModel.openSettings() }.buttonStyle(SmallPillStyle(prominent: false))
      } else {
        Button {
          asking = true
          Task {
            await allow()
            asking = false
          }
        } label: {
          Text("Allow")
        }
        .buttonStyle(SmallPillStyle())
        .disabled(asking)
        .accessibilityLabel("Allow \(title.lowercased())")
      }
    }
    .padding(16)
    .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 22))
    .animation(.settle, value: on)
    .sensoryFeedback(.success, trigger: on) { _, now in now }
  }
}

// MARK: 3 · Start a pair, or join one

struct ChooseStep: View {
  let name: String
  let start: () -> Void
  let join: () -> Void

  var body: some View {
    Screen {
      Display("Last thing, \(name).", size: 38).padding(.top, 12)
      Lead("Two people, one pair. Is this the start of yours?").padding(.top, 12)
      choice(symbol: "plus", title: "Start a pair", detail: "You'll get a code to send to your person.", prominent: true, action: start)
        .padding(.top, 32)
      choice(symbol: "keyboard", title: "I have a code", detail: "Your person sent you six letters.", prominent: false, action: join)
        .padding(.top, 12)
    } footer: {
      Text("No account, no email. Unpair and it's all deleted.").font(.footnote).foregroundStyle(Palette.secondary)
    }
    .toolbar { ToolbarItem(placement: .principal) { StepBar(step: 3, of: 3) } }
  }

  private func choice(symbol: String, title: String, detail: String, prominent: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 16) {
        Image(systemName: symbol)
          .font(.system(size: 21, weight: .bold))
          .foregroundStyle(prominent ? Palette.onViolet : Palette.peachInk)
          .frame(width: 52, height: 52)
          .background(prominent ? Palette.violet : Palette.peach, in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text(title).font(.title3.weight(.bold)).foregroundStyle(Palette.ink)
          Text(detail).font(.subheadline).foregroundStyle(Palette.secondary).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.bold))
          .foregroundStyle(prominent ? Palette.violetText : Palette.secondary)
          .accessibilityHidden(true)
      }
      .padding(20)
      .background(prominent ? Palette.lavender : Palette.ground, in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(prominent ? Palette.violet : Palette.border, lineWidth: prominent ? 2 : 1.5))
      .contentShape(RoundedRectangle(cornerRadius: 24))
    }
    .buttonStyle(Pressable(scale: 0.98))
  }
}

// MARK: Code (whoever joins)

struct JoinCodeView: View {
  let model: AppModel
  @State private var name: String
  /// No name was typed on the first screen: this screen asks for it, under the code.
  private let asksName: Bool
  @State private var code = ""
  @State private var busy = false
  @State private var misses = 0
  @FocusState private var focused: Bool
  @FocusState private var nameFocused: Bool
  @Environment(\.dismiss) private var dismiss

  init(model: AppModel, name: String) {
    self.model = model
    _name = State(initialValue: name)
    asksName = name.isEmpty
  }

  private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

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
            // The six letters are in: on to the name, when it's still missing.
            if clean.count == 6, asksName, trimmed.isEmpty { nameFocused = true }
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

      if asksName {
        Text("Your first name").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).padding(.top, 28)
        TextField("First name", text: $name)
          .textContentType(.givenName)
          .submitLabel(.join)
          .focused($nameFocused)
          .padding(.horizontal, 16)
          .frame(minHeight: 52)
          .background(Palette.lavender, in: RoundedRectangle(cornerRadius: 16))
          .overlay(RoundedRectangle(cornerRadius: 16).stroke(nameFocused ? Palette.violet : Palette.border, lineWidth: nameFocused ? 2 : 1))
          .animation(.press, value: nameFocused)
          .padding(.top, 8)
          .onSubmit(join)
        Text("So they see who joined.").font(.footnote).foregroundStyle(Palette.secondary).padding(.top, 6)
      }

      if let error = model.error { ErrorLine(error) }
    } footer: {
      Button(busy ? "Joining…" : "Join", action: join)
      .buttonStyle(PillStyle())
      .disabled(code.count != 6 || trimmed.isEmpty || busy)
      Button("I don't have a code") { dismiss() }.buttonStyle(QuietStyle())
    }
    .onAppear {
      model.error = nil
      focused = true
    }
  }

  private func join() {
    guard code.count == 6, !trimmed.isEmpty, !busy else { return }
    busy = true
    Task {
      await model.pair(name: trimmed, code: code)
      busy = false
    }
  }
}

// MARK: Wake time

struct WakeTimeView: View {
  let model: AppModel
  /// Set from Home: saving closes the sheet instead of moving on to the next setup step.
  var done: (() -> Void)? = nil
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
      Button(busy ? "Saving…" : done == nil ? "Next" : "Save") {
        busy = true
        Task {
          await model.setWindow(window)
          busy = false
          if model.error == nil {
            if let done { done() } else { model.finishWakeTime() }
          }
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
  /// The App Store page, so the message installs the app in one tap.
  static let appStoreLink: String? = "https://apps.apple.com/app/id6840623428"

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
