import AVFoundation
import UIKit
import MediaPlayer
import UserNotifications
import os

/// Alarmy's way, on top of AlarmKit. While the app stays open in the background overnight, it keeps itself awake with
/// a silent sound and rings by itself at the minute: the voice loops at full blast and the morning opens on the app's
/// own screen (the sentence to type, the dare), not on iOS's alarm with its Stop slider. It stops only when the
/// mission is done. AlarmKit stays as the safety net, a minute behind (and kept two minutes ahead while the app
/// rings): if the app was swiped away, iOS's own alarm still rings.
@MainActor final class NightWatch {
  static let shared = NightWatch()
  /// How long iOS's alarm waits behind the app's own ring.
  static let safety: TimeInterval = 60

  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "night")
  private var ring: (date: Date, sound: String?)?
  private var timer: Timer?
  private var keepAwake: AVAudioPlayer?
  private var ringer: AVAudioPlayer?
  private var nudge: Timer?
  /// Rung and not done: the mission is waiting.
  private(set) var ringing = false
  /// Ringing, or an alarm within 12 hours: closing the app now stops its own ring.
  var watchingTonight: Bool { ringing || (ring.map { $0.date > .now && $0.date.timeIntervalSinceNow < 12 * 3600 } ?? false) }

  private init() {
    NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
      // A call or another app took the sound: when it's over, the night goes on.
      let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) == .ended
      MainActor.assumeIsolated { if ended { NightWatch.shared.resumeAfterInterruption() } }
    }
  }

  /// The ring set for this phone (nil: none). Called each time the alarm is set.
  func watch(date: Date?, sound: String?) {
    timer?.invalidate()
    timer = nil
    guard let date, date > .now.addingTimeInterval(-Self.safety) else {
      ring = nil
      if !ringing { sleep() }
      return
    }
    ring = (date, sound)
    let t = Timer(fire: max(date, .now.addingTimeInterval(0.5)), interval: 0, repeats: false) { _ in
      MainActor.assumeIsolated { NightWatch.shared.ringNow() }
    }
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }

  /// The app is going to the background: stay awake if tonight's ring is within 12 hours.
  func enteredBackground() {
    guard let ring, ring.date > .now, ring.date.timeIntervalSinceNow < 12 * 3600, keepAwake == nil, !ringing else { return }
    do {
      // Mixes with whatever else plays at night (a podcast, sleep sounds): only the morning interrupts it.
      try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
      try AVAudioSession.sharedInstance().setActive(true)
      let player = try AVAudioPlayer(contentsOf: try Self.silence())
      player.numberOfLoops = -1
      player.play()
      keepAwake = player
      log.info("awake until \(ring.date, privacy: .public)")
    } catch {
      log.error("can't stay awake: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// The morning: the voice, looping, at full volume, until the mission is done.
  private func ringNow() {
    guard let ring, !ringing else { return }
    ringing = true
    // Still mixable (iOS won't let an app in the background interrupt other sound), but ducking anything else playing.
    let session = AVAudioSession.sharedInstance()
    var problem: String?
    do {
      try session.setCategory(.playback, options: [.duckOthers])
      try session.setActive(true)
    } catch {
      problem = error.localizedDescription
    }
    let file = ring.sound.map { Scheduler.sounds.appending(path: $0) }.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    ringer = (file ?? Bundle.main.url(forResource: "Sample", withExtension: "caf")).flatMap { try? AVAudioPlayer(contentsOf: $0) }
    ringer?.numberOfLoops = -1
    ringer?.volume = 1
    let playing = ringer?.play() ?? false
    // The silent sound stops only once the voice plays: never a moment with nothing keeping the app awake.
    if playing {
      keepAwake?.stop()
      keepAwake = nil
    }
    // What happened, for the debug section (a ring nobody hears is otherwise invisible).
    let volume = Int((session.outputVolume * 100).rounded())
    UserDefaults.standard.set(
      "\(Date.now.formatted(date: .omitted, time: .shortened)): \(playing ? "voice playing" : "no sound") at \(volume)% volume"
        + (file == nil ? ", sample voice" : "") + (problem.map { ", \($0)" } ?? ""),
      forKey: "lastRing")
    lockScreen()
    // iOS's alarm, the safety net, stays two minutes ahead while this one rings: if the app goes, it rings.
    pushSafety()
    nudge = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in MainActor.assumeIsolated { NightWatch.shared.pushSafety() } }
    // Locked phone: a tap on this opens the mission. On screen: it opens now.
    if let gate = Gate.stored { UserDefaults.standard.set(gate.alarmID, forKey: Keys.pendingReply) }
    let name = UserDefaults.standard.string(forKey: Keys.partnerName) ?? "Hey sleepyhead"
    let content = UNMutableNotificationContent()
    content.title = Gate.stored?.isDare == true ? "💃 \(name) dares you" : "🎙️ \(name) says hey"
    content.body = Gate.stored.map { $0.isDare ? "\($0.say) to stop it" : "Type “\($0.say)” to stop it ⌨️" } ?? "Tap to stop it ☀️"
    content.interruptionLevel = .timeSensitive  // through Sleep Focus and Do Not Disturb: it's the alarm
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ring", content: content, trigger: nil))
    // Only on screen: in the background the mission screen would start the camera and silence the voice. Otherwise
    // it opens when the app comes forward.
    if UIApplication.shared.applicationState == .active { AppModel.shared.openPendingReply() }
    log.info("ringing, playing: \(playing)")
  }

  /// The mission screen is up: it plays the voice itself while filming.
  func quiet() {
    ringer?.pause()
  }

  /// Left the mission screen without doing it: it rings again.
  func resume() {
    guard ringing, Gate.stored?.isLive == true else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
    try? AVAudioSession.sharedInstance().setActive(true)
    ringer?.play()
  }

  /// The sentence is typed or the dare done: silence, and the safety net goes.
  func done() {
    ringing = false
    ringer?.stop()
    ringer = nil
    nudge?.invalidate()
    nudge = nil
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["ring"])
    sleep()
  }

  private func sleep() {
    keepAwake?.stop()
    keepAwake = nil
  }

  private func resumeAfterInterruption() {
    if ringing { resume() } else { keepAwake?.play() }
  }

  /// Keeps iOS's alarm two minutes out while the app rings, so only a closed app lets it through.
  private func pushSafety() {
    guard ringing else { return }
    let gate = Gate.stored.flatMap { $0.until > .now ? $0 : nil }
    Task { await Scheduler.safetyNet(at: .now.addingTimeInterval(120), sound: ring?.sound, say: gate?.say, dare: gate?.isDare == true) }
  }

  /// The lock screen shows who's waking you, with nothing to pause it.
  private func lockScreen() {
    let name = UserDefaults.standard.string(forKey: Keys.partnerName) ?? "Hey sleepyhead"
    MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "\(name) is waking you", MPMediaItemPropertyArtist: "Hey Sleepyhead"]
    let commands = MPRemoteCommandCenter.shared()
    for command in [commands.pauseCommand, commands.playCommand, commands.togglePlayPauseCommand, commands.stopCommand] {
      command.isEnabled = false
    }
  }

  /// A second of silence, made once.
  private static func silence() throws -> URL {
    let url = URL.cachesDirectory.appending(path: "silence.caf")
    if FileManager.default.fileExists(atPath: url.path) { return url }
    let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8000)!
    buffer.frameLength = 8000
    if let samples = buffer.floatChannelData?[0] { samples.update(repeating: 0, count: 8000) }
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    try file.write(from: buffer)
    return url
  }
}
