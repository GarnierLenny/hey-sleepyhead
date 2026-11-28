import Foundation

/// Times of day across two time zones.
enum Clock {
  /// The next moment after `now` when it is `minute` (after midnight) in `zone`.
  static func next(_ minute: Int, in zone: TimeZone, after now: Date = .now) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = DateComponents(hour: minute / 60, minute: minute % 60)
    return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? now
  }

  /// "6:07" for a minute after midnight.
  static func label(_ minute: Int) -> String {
    String(format: "%d:%02d", minute / 60, minute % 60)
  }

  /// "1:37" — the same moment on this phone's clock.
  static func local(_ date: Date) -> String {
    date.formatted(date: .omitted, time: .shortened)
  }

  static func minute(of date: Date) -> Int {
    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
  }

  static func date(forMinute minute: Int) -> Date {
    Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
  }
}
