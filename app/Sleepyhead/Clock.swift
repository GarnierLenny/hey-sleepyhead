import Foundation

/// Times of day across two time zones. The app knows a time zone, never a town, so copy says "their time".
enum Clock {
  /// The next moment after `now` when it is `minute` (after midnight) in `zone`.
  static func next(_ minute: Int, in zone: TimeZone, after now: Date = .now) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = DateComponents(hour: minute / 60, minute: minute % 60)
    return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? now
  }

  /// "6:12 AM" or "06:12", the way this phone writes times, for that moment in `zone`.
  static func time(_ date: Date, in zone: TimeZone = .current) -> String {
    var style = Date.FormatStyle(date: .omitted, time: .shortened)
    style.timeZone = zone
    return date.formatted(style)
  }

  /// A minute after midnight in `zone`, written as a time.
  static func time(minute: Int, in zone: TimeZone) -> String { time(next(minute, in: zone), in: zone) }

  /// Whether `zone` shows the same clock as this phone right now (then "for you" lines are dropped).
  static func sameClock(as zone: TimeZone) -> Bool {
    zone.secondsFromGMT(for: .now) == TimeZone.current.secondsFromGMT(for: .now)
  }

  static func minute(of date: Date) -> Int {
    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
  }

  static func date(forMinute minute: Int) -> Date {
    Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
  }
}
