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
}

struct StopAlarmIntent: LiveActivityIntent {
  nonisolated static let title: LocalizedStringResource = "Stop"
  @Parameter(title: "Alarm ID") var alarmID: String

  nonisolated init(alarmID: String) { self.alarmID = alarmID }
  nonisolated init() { alarmID = "" }

  nonisolated func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    await Scheduler.scheduleBackup()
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
    await Scheduler.scheduleBackup()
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
    defaults.set(state.me.tz, forKey: Keys.timeZone)
    defaults.set(state.partner?.name, forKey: Keys.partnerName)

    if let incoming = state.incoming, incoming.fireAt > .now.addingTimeInterval(5), let id = UUID(uuidString: incoming.id) {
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
      await apply(Plan(key: "voice:\(incoming.id)", date: incoming.fireAt, sound: name, alarmID: id))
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

  /// After an alarm is stopped: tomorrow's backup, until a new voice arrives.
  static func scheduleBackup() async { await apply(backupPlan()) }

  static func backupPlan() -> Plan? {
    let defaults = UserDefaults.standard
    guard let data = defaults.data(forKey: Keys.window), let window = try? JSONDecoder().decode(Window.self, from: data)
    else { return nil }
    let zone = defaults.string(forKey: Keys.timeZone).flatMap(TimeZone.init(identifier:)) ?? .current
    let date = Clock.next(window.end, in: zone)
    return Plan(key: "backup:\(Int(date.timeIntervalSince1970))", date: date, sound: defaults.string(forKey: Keys.lastVoice), alarmID: UUID())
  }

  static func apply(_ plan: Plan?) async {
    guard let plan else { return }
    let manager = AlarmManager.shared
    let current = (try? manager.alarms) ?? []
    if UserDefaults.standard.string(forKey: Keys.scheduledKey) == plan.key, !current.isEmpty { return }
    for alarm in current { try? manager.cancel(id: alarm.id) }
    do {
      try await schedule(plan)
      UserDefaults.standard.set(plan.key, forKey: Keys.scheduledKey)
      log.info("scheduled \(plan.key, privacy: .public)")
    } catch {
      log.error("schedule failed: \(error.localizedDescription, privacy: .public)")
    }
  }

  private static func schedule(_ plan: Plan) async throws {
    // The one line the app owns on the lock screen is spent on the person, not the brand.
    let name = plan.sound == nil ? nil : UserDefaults.standard.string(forKey: Keys.partnerName)
    let title = name.map { LocalizedStringResource(String.LocalizationValue("\($0) says hey")) } ?? "Hey sleepyhead"
    let alert = AlarmPresentation.Alert(
      title: title,
      stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
      secondaryButton: AlarmButton(text: "Reply", textColor: .white, systemImageName: "video.fill"),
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
