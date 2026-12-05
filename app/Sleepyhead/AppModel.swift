import AVFoundation
import AlarmKit
import Foundation
import Observation
import UIKit
import UserNotifications
import os

@Observable
final class AppModel {
  static let shared = AppModel()
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "model")
  private let defaults = UserDefaults.standard

  // ponytail: the token sits in UserDefaults; move it to the Keychain if the app ever holds anything sensitive.
  private(set) var token: String? = UserDefaults.standard.string(forKey: "token")
  var state: PairState?
  var error: String?
  /// Set when the alarm's Reply button (or Home's) opens the reply camera.
  var replying: String?

  // MARK: First run

  /// Steps after pairing. Whoever starts the pair: wake time, alarms, the paywall, invite. Whoever joins: wake time,
  /// then straight to recording; their alarm permission comes after their first recording. They never pay.
  // From 1.0.2 the onboarding asks permissions and the paywall before pairing, and the wake-up time on Home:
  // after pairing, a starter only has the invite left. wakeTime and alarms remain for setups begun on 1.0.
  enum SetupStep: String { case wakeTime, alarms, invite, face, done }
  // An app set up before these steps existed has no stored step: it is done.
  private(set) var setup = SetupStep(rawValue: UserDefaults.standard.string(forKey: "setupStep") ?? "") ?? .done
  private(set) var startedThePair = UserDefaults.standard.object(forKey: "startedThePair") as? Bool ?? true
  private(set) var hasSentOnce = UserDefaults.standard.bool(forKey: "hasSentOnce")

  func advance(to step: SetupStep) {
    setup = step
    defaults.set(step.rawValue, forKey: "setupStep")
  }

  func finishWakeTime() {
    // A joiner goes straight to recording, unless an alarm is already waiting for them (the DEMO42 pair).
    advance(to: startedThePair || state?.incoming != nil ? .alarms : .done)
  }

  func finishAlarms() {
    advance(to: startedThePair && state?.partner == nil ? .invite : .done)
  }

  // MARK: Permissions, re-read whenever the app comes forward

  private(set) var alarms = AlarmManager.shared.authorizationState
  private(set) var camera = AVCaptureDevice.authorizationStatus(for: .video)
  private(set) var notifications = UNAuthorizationStatus.notDetermined

  func checkPermissions() async {
    alarms = AlarmManager.shared.authorizationState
    camera = AVCaptureDevice.authorizationStatus(for: .video)
    notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    if notifications == .authorized { UIApplication.shared.registerForRemoteNotifications() }
  }

  func askAlarms() async {
    let allowed = await Scheduler.authorize()
    await checkPermissions()
    // The demo pair: Sam's alarm starts its 2 minutes now, so a reviewer who took their time still hears it.
    if allowed, state?.demo == true, let token { _ = try? await Api.request("POST", "demo", token: token) }
    await refresh()  // schedules the alarm now that it's allowed
  }

  /// Camera and microphone, asked the evening before the first reply so 6 a.m. has no pop-up.
  func askCamera() async {
    if await AVCaptureDevice.requestAccess(for: .video) { _ = await AVAudioApplication.requestRecordPermission() }
    await checkPermissions()
  }

  func askNotifications() async {
    _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    await checkPermissions()
  }

  static func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
  }

  // MARK: What this phone remembers

  /// The voice that rang this morning, kept so Home can replay it and offer the reply after a Stop.
  struct Morning: Equatable {
    var alarmID: String
    var rangAt: Date
    var voice: URL
  }
  private(set) var morning: Morning?
  /// The sentence still to type, while this morning's alarm keeps coming back.
  private(set) var gate: Gate?
  private(set) var hasReplied = false
  private(set) var hasLastVoice = false
  private(set) var replyThumbnail: UIImage?
  /// Face photos by version ("photo:ab12cd34"): fetched once a launch, again when one changes.
  private var facePhotos: [String: UIImage] = [:]
  /// The face picked in first run, before there's a pair to send it to.
  var pendingFace: Face?

  /// Their face: the one they picked, else the first frame of their latest morning, else none (their initial).
  var partnerFace: Face? { face(of: state?.partner) ?? replyThumbnail.map(Face.photo) }
  var myFace: Face? { face(of: state?.me) ?? pendingFace }

  private func face(of person: Person?) -> Face? {
    guard let face = person?.face else { return nil }
    return face.hasPrefix("photo:") ? facePhotos[face].map(Face.photo) : .emoji(face)
  }

  /// Fetches the photos behind faces this phone hasn't seen yet.
  private func loadFaces(token: String) async {
    for (person, who) in [(state?.me, "me"), (state?.partner, "partner")] {
      guard let face = person?.face, face.hasPrefix("photo:"), facePhotos[face] == nil,
        let data = try? await Api.request("GET", "face", token: token, query: ["of": who]), let image = UIImage(data: data)
      else { continue }
      facePhotos[face] = image
    }
  }

  /// Your face from now on: a photo, an emoji, or nil for your initial. Before the pair exists, it waits.
  func setFace(_ face: Face?) async {
    guard let token else {
      pendingFace = face
      return
    }
    do {
      switch face {
      case .photo(let image):
        let square = Face.square(image)
        guard let jpeg = square.jpegData(compressionQuality: 0.8) else { return }
        let sent: [String: String] = try Api.decode(try await Api.request("POST", "face", token: token, body: jpeg, contentType: "image/jpeg"))
        if let version = sent["face"] { facePhotos[version] = square }  // no need to fetch back what we just sent
      case .emoji(let emoji):
        _ = try await Api.request("PUT", "me", token: token, json: ["face": emoji])
      case nil:
        _ = try await Api.request("PUT", "me", token: token, json: ["face": NSNull()])
      }
      pendingFace = nil
      await refresh()
    } catch {
      self.error = error.localizedDescription
    }
  }
  private var thumbnailFor: String?
  /// Every reply sent to me, newest first: the wall of mornings.
  private(set) var replies: [ReplyRef] = []
  /// First frames of replies, by reply id.
  private(set) var thumbnails: [String: UIImage] = [:]

  /// The alarm's second button asked for the reply or typing screen. Safe to call from both sides of the race:
  /// the button's own code, and the app coming forward.
  func openPendingReply() {
    reloadLocal()  // the screen needs to know whether a sentence is waiting
    guard let pending = defaults.string(forKey: Keys.pendingReply) else { return }
    defaults.removeObject(forKey: Keys.pendingReply)
    replying = pending
  }

  func reloadLocal() {
    gate = Gate.stored.flatMap { $0.isLive ? $0 : nil }
    let id = defaults.string(forKey: Keys.lastVoiceAlarm)
    let name = defaults.string(forKey: Keys.lastVoice)
    hasLastVoice = name != nil
    hasReplied = id != nil && defaults.string(forKey: Keys.repliedAlarm) == id
    let rangAt = Date(timeIntervalSince1970: defaults.double(forKey: Keys.lastVoiceAt))
    if let id, let name, rangAt < .now, Date.now.timeIntervalSince(rangAt) < 12 * 3600 {
      morning = Morning(alarmID: id, rangAt: rangAt, voice: Scheduler.sounds.appending(path: name))
    } else {
      morning = nil
    }
  }

  // MARK: The pair

  func pair(name: String, code: String?) async {
    // No wake-up time yet: it's picked on Home, and nothing can be set for this phone until it is.
    var body: [String: Any] = ["name": name, "tz": TimeZone.current.identifier, "windowSet": false]
    if let code, !code.isEmpty { body["code"] = code }
    do {
      let joined: Joined = try Api.decode(try await Api.request("POST", "pair", token: nil, json: body))
      token = joined.token
      defaults.set(joined.token, forKey: "token")
      startedThePair = code == nil
      defaults.set(startedThePair, forKey: "startedThePair")
      error = nil
      // Whoever joins with a code picks a face now; whoever started picked one after their name.
      advance(to: startedThePair ? .invite : .face)
      await refresh()
      if pendingFace != nil { await setFace(pendingFace) }
    } catch {
      self.error = error.localizedDescription
    }
  }

  func refresh() async {
    guard let token else { return }
    do {
      let state: PairState = try Api.decode(try await Api.request("GET", "me", token: token))
      self.state = state
      error = nil
      // Playing the other side of a test pair: this phone's alarms are yours, so they're left alone.
      if state.partner != nil, !playingThem {
        await Scheduler.sync(state: state, token: token)
        Notices.recordReminder(partner: state.partner, sent: state.sent)
      }
      await loadReplies(token: token, latest: state.reply)
      await loadFaces(token: token)
    } catch let e as ApiError where e.code == "unauthorized" {
      forget()  // the pair was deleted from the other phone
    } catch {
      log.error("refresh failed: \(error.localizedDescription, privacy: .public)")
      self.error = error.localizedDescription
    }
    reloadLocal()
  }

  /// The same window on every day (the first-run step).
  func setWindow(_ window: Window) async { await setSchedule(Array(repeating: window, count: 7)) }

  /// Monday to Sunday: a window, or nil for a day off.
  func setSchedule(_ days: [Window?]) async {
    guard let token else { return }
    state?.me.schedule = days
    let json: [Any] = days.map { $0.map { ["start": $0.start, "end": $0.end] as Any } ?? NSNull() }
    do {
      _ = try await Api.request("PUT", "me", token: token, json: ["schedule": json, "tz": TimeZone.current.identifier])
      await refresh()
    } catch {
      self.error = error.localizedDescription
    }
  }

  /// The sentence was typed: the alarm stops coming back, and whoever set it is told.
  func gateTyped() async {
    guard let gate else { return }
    self.gate = nil
    await Scheduler.gateDone()
    if let token {
      var req = URLRequest(url: Api.base.appending(path: "done").query(["alarmId": gate.alarmID]))
      req.httpMethod = "POST"
      req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
      try? await upload(req)  // best effort: the alarm is already over on this phone
    }
    reloadLocal()
  }

  /// Sends the recorded voice as the partner's next alarm, with the sentence they'll have to type, if any.
  /// The voice of the alarm you sent last, kept on this phone: Home plays it from the sentence.
  private(set) var sentVoiceID = UserDefaults.standard.string(forKey: "sentVoice")
  var sentVoice: SavedAlarm? { SavedAlarms.shared.all.first { $0.id.uuidString == sentVoiceID } }
  /// The sound under (or instead of) that voice.
  private(set) var sentSound = UserDefaults.standard.string(forKey: "sentSound").flatMap(AlarmSound.init(rawValue:))

  /// `audio` is what rings (the voice, the sound, or one over the other); only `voice` is kept, to send again.
  /// With `dare`, `say` is something to do on camera rather than a sentence to type.
  func send(
    audio: URL, voice: URL?, sound: AlarmSound?, at fireAt: Date, say: String = "", dare: Bool = false,
    saveAs duration: TimeInterval? = nil, reusing: SavedAlarm? = nil
  ) async throws {
    guard let token else { return }
    var query = ["fireAt": fireAt.formatted(.iso8601)]
    if !say.isEmpty { query["say"] = say }
    if dare, !say.isEmpty { query["dare"] = "1" }
    var req = URLRequest(url: Api.base.appending(path: "alarm").query(query))
    req.httpMethod = "POST"
    req.httpBody = try Data(contentsOf: audio)
    req.setValue("audio/x-caf", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    try await upload(req)
    // Every new recording is kept on this phone, to send again another night.
    let saved = voice.flatMap { voice in
      duration.flatMap { SavedAlarms.shared.add(voice: voice, duration: $0, say: say, dare: dare) }
    }
    let used = voice == nil ? nil : saved ?? reusing
    sentVoiceID = used?.id.uuidString
    defaults.set(sentVoiceID, forKey: "sentVoice")
    sentSound = sound
    defaults.set(sound?.rawValue, forKey: "sentSound")
    hasSentOnce = true
    defaults.set(true, forKey: "hasSentOnce")
    await refresh()
  }

  /// Where the morning's clip is on its way: the sent screen shows it, and a failure stays until it's sent.
  enum Sending: Equatable { case idle, sending, sent, failed(String) }
  private(set) var sending = Sending.idle
  private var toSend: (clip: URL, strokes: [Captions.Stroke]?)?

  /// Hands the clip to iOS's background upload (ReplyUploader), with its keystrokes (none for a dare, nil for a
  /// plain hello): the app replays the typing over the clip. The sent screen shows at once; this says how it went.
  func sendInBackground(clip: URL, strokes: [Captions.Stroke]?) {
    toSend = (clip, strokes)
    guard let token, let alarmID = defaults.string(forKey: Keys.lastVoiceAlarm) else {
      sending = .failed(ApiError(code: "not_found").localizedDescription)
      return
    }
    // iOS reads the clip from here, even with the app suspended: it stays until the upload ends.
    let file = Self.outbox(alarmID)
    do {
      try? FileManager.default.removeItem(at: file)
      try FileManager.default.copyItem(at: clip, to: file)
    } catch {
      sending = .failed(ApiError(code: "empty_recording").localizedDescription)
      return
    }
    var req = URLRequest(url: Api.base.appending(path: "reply").query(["alarmId": alarmID]))
    req.httpMethod = "POST"
    req.setValue("video/mp4", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    if let strokes, let header = Captions.header(strokes) { req.setValue(header, forHTTPHeaderField: "x-strokes") }
    sending = .sending
    ReplyUploader.shared.send(req, file: file, alarmID: alarmID)
  }

  func retrySend() {
    guard let toSend else { return }
    sendInBackground(clip: toSend.clip, strokes: toSend.strokes)
  }

  /// iOS says how the upload went, maybe after waking the app for it.
  /// ponytail: a failure after the app was relaunched is only logged (toSend is gone); persist toSend if it happens.
  func uploadFinished(alarmID: String, problem: String?) {
    try? FileManager.default.removeItem(at: Self.outbox(alarmID))
    if let problem {
      if toSend != nil { sending = .failed(ApiError(code: problem).localizedDescription) }
      return
    }
    defaults.set(alarmID, forKey: Keys.repliedAlarm)
    sending = .sent
    toSend = nil
    reloadLocal()
  }

  private static func outbox(_ alarmID: String) -> URL { URL.cachesDirectory.appending(path: "outbox-\(alarmID).mp4") }

  func downloadReply(_ reply: ReplyRef) async throws -> URL {
    let file = URL.cachesDirectory.appending(path: "reply-\(reply.id.prefix(8)).mp4")
    if FileManager.default.fileExists(atPath: file.path) { return file }
    var req = URLRequest(url: Api.base.appending(path: "reply").query(["id": reply.id]))
    req.setValue("Bearer \(token ?? "")", forHTTPHeaderField: "authorization")
    let (data, response) = try await URLSession.shared.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ApiError(code: "no_clip") }
    try data.write(to: file)
    return file
  }

  /// Their face for Home: the first frame of their latest reply.
  func loadReplyThumbnail() async {
    guard let reply = state?.reply else {
      replyThumbnail = nil
      thumbnailFor = nil
      return
    }
    guard thumbnailFor != reply.id else { return }
    thumbnailFor = reply.id
    replyThumbnail = await thumbnail(for: reply)
  }

  /// Plus on this phone, or anyone in the pair has it.
  var plus: Bool { Store.shared.subscribed || state?.plus == true }

  /// Bought or restored here: the pair gets Plus, so the other phone has it too.
  func plusBought() async {
    guard let token else { return }
    _ = try? await Api.request("PUT", "me", token: token, json: ["plus": true])
    await refresh()
  }

  /// My reaction to their morning, or "" to take it back. Shown at once; put back if it didn't send.
  func react(_ reply: ReplyRef, _ emoji: String) async {
    guard let token, let i = replies.firstIndex(where: { $0.id == reply.id }) else { return }
    let before = replies[i].reaction
    replies[i].reaction = emoji.isEmpty ? nil : emoji
    do {
      _ = try await Api.request("POST", "reaction", token: token, query: ["replyId": reply.id, "emoji": emoji])
    } catch {
      if let j = replies.firstIndex(where: { $0.id == reply.id }) { replies[j].reaction = before }
      self.error = error.localizedDescription
    }
  }

  /// The wall of mornings. An older server has no list: then it's just the latest reply.
  /// The server sends mornings 60 at a time, newest first: more are older than the last one here.
  private(set) var hasOlderReplies = false
  private var loadingOlder = false
  private static let page = 60

  private func loadReplies(token: String, latest: ReplyRef?) async {
    if let data = try? await Api.request("GET", "replies", token: token), let list: ReplyList = try? Api.decode(data) {
      // A refresh brings the newest 60; mornings already loaded from further back stay.
      let kept = list.replies.last.map { oldest in replies.filter { $0.created < oldest.created } } ?? []
      replies = list.replies + kept
      if kept.isEmpty { hasOlderReplies = list.replies.count == Self.page }
    } else {
      replies = latest.map { [$0] } ?? []
    }
  }

  /// The next 60 mornings, when the wall reaches the end of the ones it has.
  func loadOlderReplies() async {
    guard hasOlderReplies, !loadingOlder, let token, let oldest = replies.last else { return }
    loadingOlder = true
    defer { loadingOlder = false }
    let before = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(oldest.created)
    guard let data = try? await Api.request("GET", "replies", token: token, query: ["before": before]),
      let page: ReplyList = try? Api.decode(data)
    else { return }
    let older = page.replies.filter { $0.created < oldest.created }
    replies += older
    // Nothing new (a server from before paging sends the newest again): stop asking.
    hasOlderReplies = !older.isEmpty && page.replies.count == Self.page
  }

  /// A reply's first frame, kept in memory and in Caches so a clip is downloaded once.
  // ponytail: each frame costs one clip download; serve small thumbnails from the server if the wall gets long.
  func thumbnail(for reply: ReplyRef) async -> UIImage? {
    if let image = thumbnails[reply.id] { return image }
    let file = URL.cachesDirectory.appending(path: "thumb-\(reply.id.prefix(8)).jpg")
    if let image = UIImage(contentsOfFile: file.path) {
      thumbnails[reply.id] = image
      return image
    }
    guard let clip = try? await downloadReply(reply) else { return nil }
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: clip))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 480, height: 480)
    guard let frame = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image else { return nil }
    let image = UIImage(cgImage: frame)
    try? image.jpegData(compressionQuality: 0.8)?.write(to: file)
    thumbnails[reply.id] = image
    return image
  }

  /// Their newest reply, once, if it arrived in the last 12 hours and hasn't been shown: it opens full screen.
  func takeNewReply() -> ReplyRef? {
    guard let reply = state?.reply, defaults.string(forKey: "seenReply") != reply.id else { return nil }
    defaults.set(reply.id, forKey: "seenReply")
    return Date.now.timeIntervalSince(reply.created) < 12 * 3600 ? reply : nil
  }

  // MARK: Both sides (debug builds only)

  /// Debug builds: a test pair on this one phone, you and a partner you switch to, to set your own alarm. Your real
  /// pair's token waits aside until "Back to my real pair". Release builds: always false.
  var testPair: Bool {
    #if DEBUG
      defaults.string(forKey: Side.me) != nil
    #else
      false
    #endif
  }

  /// Signed in as the test partner, not as you.
  var playingThem: Bool {
    #if DEBUG
      token != nil && token == defaults.string(forKey: Side.them)
    #else
      false
    #endif
  }

  #if DEBUG
    private enum Side {
      static let real = "debugRealToken", me = "debugMe", them = "debugThem"
    }

    /// Your real pair (if this phone has one) waits aside; "End" brings it back.
    var realPairAside: Bool { defaults.string(forKey: Side.real) != nil }

    /// From Settings (you're paired) or from the first-run choice (`me` is the name just typed).
    func startTestPair(me name: String? = nil, partner: String) async {
      let tz = TimeZone.current.identifier
      do {
        // You start it with no wake-up time, like a new user: Home asks for one first.
        let me: Joined = try Api.decode(
          try await Api.request("POST", "pair", token: nil, json: ["name": name ?? state?.me.name ?? "Me", "tz": tz, "windowSet": false]))
        let them: Joined = try Api.decode(
          try await Api.request("POST", "pair", token: nil, json: ["name": partner, "tz": tz, "code": me.code]))
        if let token { defaults.set(token, forKey: Side.real) }
        defaults.set(me.token, forKey: Side.me)
        defaults.set(them.token, forKey: Side.them)
        use(me.token)
        await refresh()
      } catch {
        self.error = error.localizedDescription
      }
    }

    func switchSide() async {
      guard let me = defaults.string(forKey: Side.me), let them = defaults.string(forKey: Side.them) else { return }
      use(playingThem ? me : them)
      await refresh()
    }

    /// Deletes the test pair and signs your real pair back in; its alarm is set again on the refresh.
    func endTestPair() async {
      if let me = defaults.string(forKey: Side.me) { _ = try? await Api.request("DELETE", "me", token: me) }
      let real = defaults.string(forKey: Side.real)
      for key in [Side.real, Side.me, Side.them, Keys.gate, Keys.scheduledKey] { defaults.removeObject(forKey: key) }
      guard let real else { return forget() }
      use(real)
      await refresh()
    }

    /// Debug builds: the alarm set for whoever is signed in, as if it were the morning. Their voice, their sentence or
    /// dare (a sample sentence when nothing is recorded for you, then the reply has nowhere to go), ringing in 10
    /// seconds from the app itself (put it in the background or lock the phone), iOS's alarm a minute behind; the real
    /// alarm is set again on the next refresh.
    func ringSoon() async {
      guard let token, let state, await Scheduler.authorize() else { return }
      let defaults = UserDefaults.standard
      var sound = defaults.string(forKey: Keys.lastVoice)
      if let incoming = state.incoming {
        let name = "voice-\(incoming.id.prefix(8)).caf"
        let file = Scheduler.sounds.appending(path: name)
        if !FileManager.default.fileExists(atPath: file.path), let audio = try? await Scheduler.download(alarm: incoming.id, token: token) {
          try? FileManager.default.createDirectory(at: Scheduler.sounds, withIntermediateDirectories: true)
          try? audio.write(to: file)
        }
        if FileManager.default.fileExists(atPath: file.path) { sound = name }
        defaults.set(incoming.id, forKey: Keys.lastVoiceAlarm)
        defaults.set(incoming.fireAt.timeIntervalSince1970, forKey: Keys.lastVoiceAt)
      }
      if let sound { defaults.set(sound, forKey: Keys.lastVoice) }
      let date = Date.now.addingTimeInterval(10)
      defaults.removeObject(forKey: Keys.gate)  // a mission still coming back would keep this one from being set
      let incoming = state.incoming
      await Scheduler.apply(
        Scheduler.Plan(
          key: "test:\(Int(Date.now.timeIntervalSince1970))", date: date, sound: sound,
          alarmID: incoming.flatMap { UUID(uuidString: $0.id) } ?? UUID(),
          say: incoming?.say ?? "Good morning sunshine ☀️", dare: incoming?.dare == true))
      reloadLocal()
    }

    private func use(_ new: String) {
      token = new
      defaults.set(new, forKey: "token")
      replies = []
      thumbnails = [:]
      replyThumbnail = nil
      thumbnailFor = nil
    }
  #endif

  func unpair() async {
    if let token { _ = try? await Api.request("DELETE", "me", token: token) }
    forget()
  }

  private func forget() {
    for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
    for key in [
      "token", "setupStep", "startedThePair", "hasSentOnce", Keys.window, Keys.timeZone, Keys.lastVoice, Keys.lastVoiceAlarm,
      Keys.lastVoiceAt, Keys.partnerName, Keys.repliedAlarm, Keys.scheduledKey, Keys.gate, Keys.schedule,
    ] {
      defaults.removeObject(forKey: key)
    }
    try? FileManager.default.removeItem(at: Scheduler.sounds)
    SavedAlarms.shared.deleteAll()  // "delete everything" means these too
    sentVoiceID = nil
    defaults.removeObject(forKey: "sentVoice")
    sentSound = nil
    defaults.removeObject(forKey: "sentSound")
    token = nil
    state = nil
    hasSentOnce = false
    startedThePair = true
    setup = .done
    replyThumbnail = nil
    thumbnailFor = nil
    replies = []
    thumbnails = [:]
    defaults.removeObject(forKey: "seenReply")
    reloadLocal()
  }

  private func upload(_ req: URLRequest) async throws {
    let data: Data, response: URLResponse
    do { (data, response) = try await URLSession.shared.data(for: req) } catch { throw ApiError(code: "offline") }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["code"] as? String
      throw ApiError(code: code ?? "http_\(status)")
    }
  }

  // MARK: Push

  func savePushToken(_ data: Data) async {
    guard let token else { return }
    let hex = data.map { String(format: "%02x", $0) }.joined()
    #if DEBUG
      let env = "sandbox"
    #else
      let env = "production"
    #endif
    _ = try? await Api.request("PUT", "me", token: token, json: ["pushToken": hex, "pushEnv": env])
  }
}
