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

  // MARK: Days

  static let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

  private static func calendar(_ zone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar
  }

  /// Minutes after midnight on that date, in `zone`.
  static func minuteOfDay(_ date: Date, in zone: TimeZone) -> Int {
    let parts = calendar(zone).dateComponents([.hour, .minute], from: date)
    return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
  }

  /// "in 3 h 55 min", "in 12 min".
  static func countdown(to date: Date, now: Date = .now) -> String {
    let minutes = max(0, Int(date.timeIntervalSince(now) / 60))
    return minutes < 60 ? "in \(minutes) min" : "in \(minutes / 60) h \(minutes % 60) min"
  }

  /// 0 for Monday … 6 for Sunday, on that date in `zone`.
  static func weekday(of date: Date, in zone: TimeZone) -> Int {
    (calendar(zone).component(.weekday, from: date) + 5) % 7
  }

  /// A morning: the day (its midnight, in that zone), which weekday it is, and its window.
  struct Morning: Equatable {
    var day: Date
    var weekday: Int
    var window: Window
    var zone: TimeZone

    /// That minute after midnight, on this day.
    func date(minute: Int) -> Date { day.addingTimeInterval(Double(minute) * 60) }
    var start: Date { date(minute: window.start) }
    var end: Date { date(minute: window.end) }
    /// "Today", "Tomorrow" or the weekday, as that person sees it.
    var name: String {
      let calendar = Clock.calendar(zone)
      if calendar.isDateInToday(day) { return "Today" }
      if calendar.isDateInTomorrow(day) { return "Tomorrow" }
      return Clock.dayNames[weekday]
    }
  }

  /// The next morning whose window hasn't ended (with a minute to spare), within a week.
  static func nextMorning(_ days: [Window?], in zone: TimeZone, after now: Date = .now) -> Morning? {
    let calendar = calendar(zone)
    let today = calendar.startOfDay(for: now)
    for offset in 0...7 {
      guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
      let weekday = weekday(of: day, in: zone)
      guard days.indices.contains(weekday), let window = days[weekday] else { continue }
      let morning = Morning(day: day, weekday: weekday, window: window, zone: zone)
      if morning.end > now.addingTimeInterval(60) { return morning }
    }
    return nil
  }

  /// "about 7 hours", "less than an hour", or "on Monday" past a day.
  static func roughly(until date: Date, in zone: TimeZone, now: Date = .now) -> String {
    let hours = date.timeIntervalSince(now) / 3600
    if hours < 1 { return "in less than an hour" }
    if hours < 20 { return "in about \(Int(hours.rounded())) hours" }
    return "on \(dayNames[weekday(of: date, in: zone)])"
  }
}
