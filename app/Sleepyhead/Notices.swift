import Foundation
import UserNotifications

/// The notifications this phone posts by itself (the server sends the rest, and the ring's is in NightWatch): the
/// reminder to record tonight, the warning when the app is closed with an alarm coming, and the day before the free
/// week of Plus ends.
enum Notices {
  private static let center = UNUserNotificationCenter.current()

  /// 21:00 the evening before their next morning, while nothing is sent for it. Set again after every refresh, so
  /// sending cancels it.
  static func recordReminder(partner: Person?, sent: AlarmRef?) {
    let id = "record-reminder"
    center.removePendingNotificationRequests(withIdentifiers: [id])
    guard let partner, let next = partner.nextMorning, !(sent.map { $0.fireAt > .now } ?? false),
      let at = eveningBefore(next.end), at > .now
    else { return }
    let content = UNMutableNotificationContent()
    content.title = "🌙 \(partner.name) wakes at \(Clock.time(next.end, in: partner.timeZone)) tomorrow"
    content.body = "Nothing recorded yet. Your voice, 30 seconds 🎙️🤫"
    content.sound = .default
    add(id, content, at: at)
  }

  /// 21:00 here, the day before `morning`.
  static func eveningBefore(_ morning: Date, calendar: Calendar = .current) -> Date? {
    guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: morning) else { return nil }
    return calendar.date(bySettingHour: 21, minute: 0, second: 0, of: dayBefore)
  }

  /// The app is being swiped away while it keeps watch for an alarm: its own ring and the mission won't happen,
  /// only iOS's backup alarm. Posted a second later, so it outlives the app.
  static func closedWarning(partner: String?) {
    let content = UNMutableNotificationContent()
    content.title = "⚠️ Hey Sleepyhead doesn't work when closed"
    content.body = "Open it again so \(partner.map { "\($0)'s voice" } ?? "the voice") can wake you properly 🌙 Only your iPhone's backup alarm will ring."
    content.sound = .default
    content.interruptionLevel = .timeSensitive  // it matters tonight, Sleep Focus or not
    let done = DispatchSemaphore(value: 0)
    center.add(UNNotificationRequest(identifier: "closed", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))) { _ in
      done.signal()
    }
    _ = done.wait(timeout: .now() + 1)  // the app is ending: let the request reach iOS first
  }

  /// The day before a free week of Plus turns into the paid plan (only when it will renew).
  static func trialReminder(ends: Date?) {
    let id = "plus-trial"
    center.removePendingNotificationRequests(withIdentifiers: [id])
    guard let at = ends?.addingTimeInterval(-24 * 3600), at > .now else { return }
    let content = UNMutableNotificationContent()
    content.title = "⭐ Plus ends its free week tomorrow"
    content.body = "It continues by itself. Change it anytime in Settings."
    content.sound = .default
    add(id, content, at: at)
  }

  private static func add(_ id: String, _ content: UNMutableNotificationContent, at date: Date) {
    let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
  }

  #if DEBUG
    static func check() {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
      let monday630 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 6, minute: 30))!
      let sunday21 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 21))!
      assert(eveningBefore(monday630, calendar: calendar) == sunday21)
    }
  #endif
}
