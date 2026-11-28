import AVKit
import SwiftUI

// MARK: Onboarding

struct OnboardingView: View {
  let model: AppModel
  @State private var name = ""
  @State private var code = ""
  @State private var joining = false
  @State private var busy = false

  var body: some View {
    VStack(spacing: 20) {
      Spacer()
      Text("Hey Sleepyhead").font(.system(.largeTitle, design: .rounded, weight: .bold))
      Text("You snooze a buzzer.\nYou don't snooze them.")
        .multilineTextAlignment(.center)
        .foregroundStyle(.secondary)
      Spacer()
      TextField("Your first name", text: $name)
        .textContentType(.givenName)
        .textFieldStyle(.roundedBorder)
      if joining {
        TextField("Their 6-letter code", text: $code)
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
          .textFieldStyle(.roundedBorder)
      }
      Button {
        busy = true
        Task {
          await model.pair(name: name.trimmingCharacters(in: .whitespaces), code: joining ? code : nil)
          busy = false
        }
      } label: {
        Text(joining ? "Join" : "Start a pair").frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || busy || (joining && code.count != 6))
      Button(joining ? "I don't have a code" : "I have a code") { joining.toggle() }
      if let error = model.error { Text(error).foregroundStyle(.red).font(.footnote) }
      Spacer()
    }
    .padding(24)
  }
}

// MARK: Waiting for the other person

struct WaitingView: View {
  let model: AppModel
  let code: String

  var body: some View {
    VStack(spacing: 24) {
      Spacer()
      Text("Send this code to your person").font(.headline)
      Text(code)
        .font(.system(size: 48, weight: .bold, design: .monospaced))
        .textSelection(.enabled)
      ShareLink(item: "Wake me up with Hey Sleepyhead. Get the app and join me with the code \(code)") {
        Label("Share the code", systemImage: "square.and.arrow.up")
      }
      .buttonStyle(.borderedProminent)
      Text("Waiting for them to join…").foregroundStyle(.secondary)
      Spacer()
      Button("Cancel and delete", role: .destructive) { Task { await model.unpair() } }
    }
    .padding(24)
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(4))
        await model.refresh()
      }
    }
  }
}

// MARK: Home

struct Clip: Identifiable {
  let url: URL
  var id: URL { url }
}

struct HomeView: View {
  let model: AppModel
  @State private var start = Date.now
  @State private var end = Date.now
  @State private var recording = false
  @State private var clip: Clip?
  @State private var confirmUnpair = false

  var body: some View {
    if let state = model.state, let partner = state.partner {
      NavigationStack {
        List {
          Section("Your mornings") {
            DatePicker("Wake me from", selection: $start, displayedComponents: .hourAndMinute)
            DatePicker("Until", selection: $end, displayedComponents: .hourAndMinute)
            Text(status(state, partner)).font(.callout).foregroundStyle(.secondary)
          }

          Section("Wake \(partner.name) up") {
            Text(partnerWindow(partner)).font(.callout).foregroundStyle(.secondary)
            if let sent = state.sent {
              Label("Set for \(time(sent.fireAt, in: partner.timeZone)) their time", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            }
            Button(state.sent == nil ? "Record \(partner.name)'s alarm" : "Record a new one") { recording = true }
          }

          if let reply = state.reply {
            Section("\(partner.name)'s reply") {
              Button {
                Task { if let url = try? await model.downloadReply(reply) { clip = Clip(url: url) } }
              } label: {
                Label("Watch \(partner.name) wake up", systemImage: "play.circle.fill")
              }
            }
          }

          Section {
            Button("Unpair and delete everything", role: .destructive) { confirmUnpair = true }
          } footer: {
            Text(state.code.map { "Paired with \(partner.name) · code \($0)" } ?? "Paired with \(partner.name)")
          }
        }
        .navigationTitle("You & \(partner.name)")
        .refreshable { await model.refresh() }
        .sheet(isPresented: $recording) { RecordSheet(model: model, partner: partner) }
        .sheet(item: $clip) { ClipView(url: $0.url, name: partner.name) }
        .confirmationDialog("Unpair from \(partner.name)?", isPresented: $confirmUnpair, titleVisibility: .visible) {
          Button("Unpair and delete", role: .destructive) { Task { await model.unpair() } }
        } message: {
          Text("Deletes both of you, every voice and every reply. This can't be undone.")
        }
        .task {
          start = Clock.date(forMinute: state.me.window.start)
          end = Clock.date(forMinute: state.me.window.end)
        }
        .onChange(of: start) { saveWindow() }
        .onChange(of: end) { saveWindow() }
      }
    }
  }

  private func saveWindow() {
    let s = Clock.minute(of: start)
    let e = min(max(Clock.minute(of: end), s), s + 180)  // after the start, at most 3 hours
    let window = Window(start: s, end: e)
    guard window != model.state?.me.window else { return }
    if e != Clock.minute(of: end) { end = Clock.date(forMinute: e) }
    Task { await model.setWindow(window) }
  }

  private func status(_ state: PairState, _ partner: Person) -> String {
    if let incoming = state.incoming, incoming.fireAt > .now {
      return "\(partner.name) has set your next alarm. You'll find out what and when as it rings 🤫"
    }
    let voice = UserDefaults.standard.string(forKey: Keys.lastVoice) != nil ? "their last voice" : "a normal tone"
    return "Nothing from \(partner.name) yet. Your backup rings at \(Clock.label(state.me.window.end)) with \(voice)."
  }

  private func partnerWindow(_ p: Person) -> String {
    let from = Clock.next(p.window.start, in: p.timeZone), to = Clock.next(p.window.end, in: p.timeZone)
    let theirs = "\(Clock.label(p.window.start)) and \(Clock.label(p.window.end))"
    if p.timeZone.secondsFromGMT() == TimeZone.current.secondsFromGMT() { return "\(p.name) wakes between \(theirs)." }
    return "\(p.name) wakes between \(theirs) their time (\(Clock.local(from))–\(Clock.local(to)) for you)."
  }

  private func time(_ date: Date, in zone: TimeZone) -> String {
    var style = Date.FormatStyle(date: .omitted, time: .shortened)
    style.timeZone = zone
    return date.formatted(style)
  }
}

// MARK: Recording their alarm

struct RecordSheet: View {
  let model: AppModel
  let partner: Person
  @State private var recorder = VoiceRecorder()
  @State private var minute = 0
  @State private var sending = false
  @State private var error: String?
  @Environment(\.dismiss) private var dismiss

  private var fireAt: Date { Clock.next(minute, in: partner.timeZone) }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text("Say something that gets \(partner.name) out of bed. Up to 30 seconds. It plays loud.")
          Button {
            do {
              if recorder.isRecording {
                try recorder.stop()
              } else {
                Task {
                  do {
                    try await recorder.start()
                    try? await Task.sleep(for: .seconds(VoiceRecorder.maxSeconds - 1))
                    if recorder.isRecording { try? recorder.stop() }
                  } catch { self.error = error.localizedDescription }
                }
              }
            } catch { self.error = error.localizedDescription }
          } label: {
            Label(
              recorder.isRecording ? "Stop" : recorder.recorded == nil ? "Record" : "Record again",
              systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
          }
          .foregroundStyle(recorder.isRecording ? .red : .accentColor)
          if recorder.recorded != nil, !recorder.isRecording {
            Button("Listen", systemImage: "play.circle") { recorder.play() }
          }
        }

        Section {
          Picker("Minute", selection: $minute) {
            ForEach(partner.window.start...partner.window.end, id: \.self) { Text(Clock.label($0)).tag($0) }
          }
          .pickerStyle(.wheel)
          Button("Surprise me", systemImage: "dice") { minute = Int.random(in: partner.window.start...partner.window.end) }
        } header: {
          Text("When it rings, \(partner.name)'s time")
        } footer: {
          Text("That's \(Clock.local(fireAt)) for you. \(partner.name) won't know until it rings.")
        }

        if let error { Text(error).foregroundStyle(.red) }
      }
      .navigationTitle("\(partner.name)'s alarm")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(sending ? "Sending…" : "Send") {
            guard let voice = recorder.recorded else { return }
            sending = true
            Task {
              do {
                try await model.send(voice: voice, at: fireAt)
                dismiss()
              } catch {
                self.error = error.localizedDescription
              }
              sending = false
            }
          }
          .disabled(recorder.recorded == nil || recorder.isRecording || sending)
        }
      }
      .onAppear { minute = Int.random(in: partner.window.start...partner.window.end) }
    }
  }
}

// MARK: Reply

struct ReplyView: View {
  let model: AppModel
  @State private var camera = ReplyCamera()
  @State private var sending = false
  @State private var sent: URL?
  @State private var error: String?
  @Environment(\.dismiss) private var dismiss

  private var partnerName: String { model.state?.partner?.name ?? "them" }
  private var voice: URL? {
    UserDefaults.standard.string(forKey: Keys.lastVoice).map { Scheduler.sounds.appending(path: $0) }
  }

  var body: some View {
    ZStack {
      if camera.hasCamera {
        CameraPreview(session: camera.session).ignoresSafeArea()
      } else {
        Color.black.ignoresSafeArea()
        Text("No camera on this device").foregroundStyle(.white)
      }
      if case .done(let movie) = camera.phase {
        VideoPlayer(player: AVPlayer(url: movie)).ignoresSafeArea()
      }

      VStack(spacing: 16) {
        Text(header)
          .font(.headline)
          .padding(.horizontal, 16).padding(.vertical, 8)
          .background(.ultraThinMaterial, in: Capsule())
        Spacer()
        if let error { Text(error).foregroundStyle(.white).padding(8).background(.red.opacity(0.8), in: .rect(cornerRadius: 8)) }
        controls
        Button("Close") { camera.shutDown(); dismiss() }
          .foregroundStyle(.white)
      }
      .padding()
    }
    .task { await camera.prepare() }
    .onDisappear { camera.shutDown() }
  }

  private var header: String {
    switch camera.phase {
    case .idle: "Say good morning to \(partnerName)"
    case .recording: "● Their voice plays, then answer"
    case .done: sent == nil ? "Send it?" : "Sent to \(partnerName) ✓"
    case .failed(let message): message
    }
  }

  @ViewBuilder private var controls: some View {
    switch camera.phase {
    case .idle:
      Button { camera.record(playing: voice) } label: {
        Circle().fill(.red).frame(width: 76, height: 76).overlay(Circle().stroke(.white, lineWidth: 4))
      }
      .accessibilityLabel("Record reply")
      .disabled(!camera.hasCamera)
    case .recording:
      Button { camera.stop() } label: {
        RoundedRectangle(cornerRadius: 8).fill(.red).frame(width: 40, height: 40)
          .padding(18).overlay(Circle().stroke(.white, lineWidth: 4))
      }
      .accessibilityLabel("Stop")
    case .done(let movie):
      HStack(spacing: 12) {
        if let sent {
          ShareLink(item: sent) { Label("Save or post", systemImage: "square.and.arrow.up") }
            .buttonStyle(.borderedProminent)
        } else {
          Button("Retake") { camera.retake() }.buttonStyle(.bordered)
          Button(sending ? "Sending…" : "Send to \(partnerName)") { send(movie) }
            .buttonStyle(.borderedProminent)
            .disabled(sending)
        }
      }
    case .failed:
      Button("Try again") { camera.retake() }.buttonStyle(.bordered)
    }
  }

  private func send(_ movie: URL) {
    guard let alarm = UserDefaults.standard.string(forKey: Keys.lastVoiceAlarm) else {
      error = "There's no voice to answer yet."
      return
    }
    sending = true
    Task {
      do {
        let clip = try await ReplyCamera.export(movie)
        try await model.sendReply(clip: clip, to: alarm)
        sent = clip
        error = nil
      } catch {
        self.error = error.localizedDescription
      }
      sending = false
    }
  }
}

// MARK: Watching their reply

struct ClipView: View {
  let url: URL
  let name: String
  @State private var player: AVPlayer?

  var body: some View {
    NavigationStack {
      VideoPlayer(player: player)
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle("\(name) woke up")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: url) }
        .onAppear {
          player = AVPlayer(url: url)
          player?.play()
        }
    }
  }
}
