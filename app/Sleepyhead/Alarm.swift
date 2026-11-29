import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import os

nonisolated struct SleepyMetadata: AlarmMetadata {}

nonisolated enum Keys {
  /// Set by ReplyIntent when the alarm's Reply button opens the app.
  static let pendingReply = "pendingReplyAlarmID"
  static let window = "window"
  /// This person's seven days (JSON [Window?], Monday first): the backup rings at the end of the next one that's on.
  static let schedule = "schedule"
  static let timeZone = "timeZone"
  /// The last voice received: the backup alarm plays it, and a reply to the backup answers it.
  static let lastVoice = "lastVoice"
  static let lastVoiceAlarm = "lastVoiceAlarm"
  /// When that voice was set to ring (seconds since 1970): the morning after, Home offers it again.
  static let lastVoiceAt = "lastVoiceAt"
  static let partnerName = "partnerName"
  /// The alarm the last reply answered.
  static let repliedAlarm = "repliedAlarm"
  static let scheduledKey = "scheduledKey"
  /// The sentence still to type and the rings still to come (a Gate, as JSON).
  static let gate = "gate"
}

/// A sentence your person wrote, to type before the alarm stops coming back. iOS always lets Stop silence a ring,
/// so the next rings are set in advance and removed once the sentence is typed.
nonisolated struct Gate: Codable, Equatable {
  var alarmID: String
  var say: String
  var firstRing: Date
  /// When it rings again while the sentence isn't typed.
  var comebacks: [Date]

  static let every: TimeInterval = 180
  static let times = 5

  var until: Date { comebacks.last ?? firstRing }
  /// It has rung and can ring again: the sentence is waiting.
  var isLive: Bool { firstRing <= .now && until > .now }
  var next: Date? { comebacks.first { $0 > .now } }

  static var stored: Gate? {
    UserDefaults.standard.data(forKey: Keys.gate).flatMap { try? JSONDecoder().decode(Gate.self, from: $0) }
  }

  static func matches(_ typed: String, _ wanted: String) -> Bool { Sentence.matches(typed, wanted) }
}

struct StopAlarmIntent: LiveActivityIntent {
  nonisolated static let title: LocalizedStringResource = "Stop"
  @Parameter(title: "Alarm ID") var alarmID: String

  nonisolated init(alarmID: String) { self.alarmID = alarmID }
  nonisolated init() { alarmID = "" }

  nonisolated func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    await Scheduler.afterRing()
    await AppModel.shared.reloadLocal()  // if the app is on screen, Home now says the alarm is coming back
    return .result()
  }
}

struct ReplyIntent: LiveActivityIntent {
  nonisolated static let title: LocalizedStringResource = "Reply"
  nonisolated static let openAppWhenRun = true
  @Parameter(title: "Alarm ID") var alarmID: String

  nonisolated init(alarmID: String) { self.alarmID = alarmID }
  nonisolated init() { alarmID = "" }

  nonisolated func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    UserDefaults.standard.set(alarmID, forKey: Keys.pendingReply)
    // Told directly, not only on the app coming forward: the alarm can ring over the app while it's already on
    // screen, and then nothing "opens".
    await AppModel.shared.openPendingReply()
    await Scheduler.afterRing()
    return .result()
  }
}

/// Keeps exactly one alarm on the phone for the next morning: the voice your person recorded, at the minute they
/// picked, or else a backup at the end of your window with the last voice you got. Never a silent morning.
enum Scheduler {
  private static let log = Logger(subsystem: "com.lennygarnier.sleepy", category: "scheduler")
  static var sounds: URL { URL.libraryDirectory.appending(path: "Sounds") }

  struct Plan: Equatable {
    var key: String
    var date: Date
    var sound: String?
    var alarmID: UUID
    /// The sentence to type, when whoever recorded the voice wrote one: then the alarm comes back until it's typed.
    var say: String? = nil
  }

  private static var asking: Task<Bool, Never>?

  /// One permission prompt even when several refreshes ask at once.
  static func authorize() async -> Bool {
    let manager = AlarmManager.shared
    if manager.authorizationState == .authorized { return true }
    if let asking { return await asking.value }
    let task = Task { (try? await AlarmManager.shared.requestAuthorization()) == .authorized }
    asking = task
    defer { asking = nil }
    return await task.value
  }

  /// Called after every refresh: downloads the incoming voice if needed and sets the right alarm.
  static func sync(state: PairState, token: String) async {
    // Never prompts: alarms are asked for in their own onboarding step, with the reason.
    guard AlarmManager.shared.authorizationState == .authorized else { return }
    let defaults = UserDefaults.standard
    defaults.set(try? JSONEncoder().encode(state.me.window), forKey: Keys.window)
    defaults.set(try? JSONEncoder().encode(state.me.days), forKey: Keys.schedule)
    defaults.set(state.me.tz, forKey: Keys.timeZone)
    defaults.set(state.partner?.name, forKey: Keys.partnerName)

    #if DEBUG
      // A test alarm set from Settings is left alone until its last ring.
      if defaults.double(forKey: debugUntilKey) > Date.now.timeIntervalSince1970 { return }
    #endif

    // While an alarm is still coming back, its rings are left alone.
    if let gate = Gate.stored {
      if gate.isLive { return }
      if gate.until <= .now { defaults.removeObject(forKey: Keys.gate) }
    }

    // A voice set for a day you've since switched off doesn't ring.
    let dayOn = { (date: Date) in state.me.days[Clock.weekday(of: date, in: state.me.timeZone)] != nil }
    if let incoming = state.incoming, incoming.fireAt > .now.addingTimeInterval(5), dayOn(incoming.fireAt),
      let id = UUID(uuidString: incoming.id)
    {
      let name = "voice-\(incoming.id.prefix(8)).caf"
      let file = sounds.appending(path: name)
      if !FileManager.default.fileExists(atPath: file.path) {
        do {
          let audio = try await download(alarm: incoming.id, token: token)
          try FileManager.default.createDirectory(at: sounds, withIntermediateDirectories: true)
          try audio.write(to: file)
        } catch {
          log.error("voice download failed: \(error.localizedDescription, privacy: .public)")
          await apply(backupPlan())
          return
        }
      }
      defaults.set(name, forKey: Keys.lastVoice)
      defaults.set(incoming.id, forKey: Keys.lastVoiceAlarm)
      defaults.set(incoming.fireAt.timeIntervalSince1970, forKey: Keys.lastVoiceAt)
      await apply(Plan(key: "voice:\(incoming.id)", date: incoming.fireAt, sound: name, alarmID: id, say: incoming.say))
    } else {
      await apply(backupPlan())
    }
  }

  static func download(alarm id: String, token: String) async throws -> Data {
    var req = URLRequest(url: Api.base.appending(path: "alarm").query(["id": id]))
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    let (data, response) = try await URLSession.shared.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200, data.count > 1000 else { throw ApiError(code: "no_voice") }
    return data
  }

  /// After a ring is stopped: tomorrow's backup, unless this alarm still has rings to come.
  static func afterRing() async {
    if let gate = Gate.stored, gate.until > .now { return }
    await apply(backupPlan())
  }

  /// The sentence was typed: the alarm is over for good.
  static func gateDone() async {
    #if DEBUG
      UserDefaults.standard.removeObject(forKey: debugUntilKey)
    #endif
    UserDefaults.standard.removeObject(forKey: Keys.gate)
    UserDefaults.standard.removeObject(forKey: Keys.scheduledKey)
    for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
    await apply(backupPlan())
  }

  #if DEBUG
    static let debugUntilKey = "debugUntil"

    /// Test lever, debug builds only: an alarm with a sentence that rings in `seconds`, then every minute (not
    /// every three) until it's typed. It plays the last voice received, or the normal tone.
    static func debugRing(in seconds: TimeInterval = 20, say: String = "I'm up, I promise") async -> Bool {
      guard await authorize() else { return false }
      let defaults = UserDefaults.standard
      for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
      let first = Date.now.addingTimeInterval(seconds)
      let comebacks = (1...Gate.times).map { first.addingTimeInterval(Double($0) * 60) }
      let sound = defaults.string(forKey: Keys.lastVoice)
      let id = UUID()
      do {
        try await schedule(Plan(key: "debug", date: first, sound: sound, alarmID: id, say: say))
        for date in comebacks {
          try await schedule(Plan(key: "debug", date: date, sound: sound, alarmID: UUID(), say: say), comeback: true)
        }
      } catch {
        log.error("debug ring failed: \(error.localizedDescription, privacy: .public)")
        return false
      }
      let gate = Gate(alarmID: id.uuidString.lowercased(), say: say, firstRing: first, comebacks: comebacks)
      defaults.set(try? JSONEncoder().encode(gate), forKey: Keys.gate)
      defaults.set("debug", forKey: Keys.scheduledKey)
      defaults.set(gate.until.timeIntervalSince1970, forKey: debugUntilKey)
      return true
    }

    /// Test lever: a sentence waiting to be typed, with no alarm behind it.
    static func debugGate(say: String = "I'm up, I promise") {
      let gate = Gate(
        alarmID: UUID().uuidString.lowercased(), say: say, firstRing: .now.addingTimeInterval(-1),
        comebacks: [.now.addingTimeInterval(900)])
      UserDefaults.standard.set(try? JSONEncoder().encode(gate), forKey: Keys.gate)
    }
  #endif

  static func backupPlan() -> Plan? {
    let defaults = UserDefaults.standard
    let zone = defaults.string(forKey: Keys.timeZone).flatMap(TimeZone.init(identifier:)) ?? .current
    let days: [Window?]
    if let data = defaults.data(forKey: Keys.schedule), let stored = try? JSONDecoder().decode([Window?].self, from: data) {
      days = stored
    } else if let data = defaults.data(forKey: Keys.window), let window = try? JSONDecoder().decode(Window.self, from: data) {
      days = Array(repeating: window, count: 7)
    } else {
      return nil
    }
    // At the end of the next morning that's on. Every day off: nothing to ring.
    guard let morning = Clock.nextMorning(days, in: zone) else { return Plan(key: "none", date: .distantPast, sound: nil, alarmID: UUID()) }
    let date = morning.end
    return Plan(key: "backup:\(Int(date.timeIntervalSince1970))", date: date, sound: defaults.string(forKey: Keys.lastVoice), alarmID: UUID())
  }

  static func apply(_ plan: Plan?) async {
    guard let plan else { return }
    let manager = AlarmManager.shared
    let current = (try? manager.alarms) ?? []
    if UserDefaults.standard.string(forKey: Keys.scheduledKey) == plan.key, !current.isEmpty { return }
    for alarm in current { try? manager.cancel(id: alarm.id) }
    if plan.key == "none" {  // every day is off
      UserDefaults.standard.set(plan.key, forKey: Keys.scheduledKey)
      UserDefaults.standard.removeObject(forKey: Keys.gate)
      return
    }
    do {
      try await schedule(plan)
      var gate: Gate?
      if let say = plan.say, !say.isEmpty {
        let comebacks = (1...Gate.times).map { plan.date.addingTimeInterval(Double($0) * Gate.every) }
        for date in comebacks {
          try await schedule(Plan(key: plan.key, date: date, sound: plan.sound, alarmID: UUID(), say: say), comeback: true)
        }
        gate = Gate(alarmID: plan.alarmID.uuidString.lowercased(), say: say, firstRing: plan.date, comebacks: comebacks)
      }
      UserDefaults.standard.set(gate.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.gate)
      UserDefaults.standard.set(plan.key, forKey: Keys.scheduledKey)
      log.info("scheduled \(plan.key, privacy: .public)")
    } catch {
      log.error("schedule failed: \(error.localizedDescription, privacy: .public)")
    }
  }

  private static func schedule(_ plan: Plan, comeback: Bool = false) async throws {
    // The one line the app owns on the lock screen is spent on the person, not the brand.
    let name = plan.sound == nil ? nil : UserDefaults.standard.string(forKey: Keys.partnerName)
    let title =
      name.map { LocalizedStringResource(String.LocalizationValue(comeback ? "\($0) is still waiting" : "\($0) says hey")) }
      ?? "Hey sleepyhead"
    // With a sentence to type, the second button opens the typing screen instead of the reply camera.
    let second =
      plan.say?.isEmpty == false
      ? AlarmButton(text: "I'm up", textColor: .white, systemImageName: "keyboard")
      : AlarmButton(text: "Reply", textColor: .white, systemImageName: "video.fill")
    let alert = AlarmPresentation.Alert(
      title: title,
      stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
      secondaryButton: second,
      secondaryButtonBehavior: .custom
    )
    let attributes = AlarmAttributes<SleepyMetadata>(presentation: AlarmPresentation(alert: alert), tintColor: Palette.ringTint)
    let sound: AlertConfiguration.AlertSound = plan.sound.map { .named($0) } ?? .default
    let configuration = AlarmManager.AlarmConfiguration<SleepyMetadata>.alarm(
      schedule: .fixed(plan.date),
      attributes: attributes,
      stopIntent: StopAlarmIntent(alarmID: plan.alarmID.uuidString),
      secondaryIntent: ReplyIntent(alarmID: plan.alarmID.uuidString),
      sound: sound
    )
    #if targetEnvironment(simulator)
      // The simulator's SpringBoard crashes in its tone player when an AlarmKit alarm rings. Alarms ring on a phone.
      _ = configuration
    #else
      _ = try await AlarmManager.shared.schedule(id: plan.alarmID, configuration: configuration)
    #endif
  }
}
