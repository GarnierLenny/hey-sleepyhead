import SwiftUI
import os

@main
struct SleepyheadApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

  init() {
    #if DEBUG
      Gate.check()
    #endif
  }

  var body: some Scene {
    WindowGroup { RootView() }
  }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
  private let log = Logger(subsystem: "com.lennygarnier.sleepy", category: "push")

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Task { await AppModel.shared.savePushToken(deviceToken) }
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    log.error("push registration failed: \(error.localizedDescription, privacy: .public)")
  }

  /// A push means a new alarm or a reply: refresh, which sets the alarm before the morning.
  func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async
    -> UIBackgroundFetchResult
  {
    await AppModel.shared.refresh()
    return .newData
  }
}

struct ReplyTarget: Identifiable { let id: String }

/// Picks the screen from where the person is in the journey.
struct RootView: View {
  private let model = AppModel.shared
  @Environment(\.scenePhase) private var scenePhase

  private enum Route { case onboarding, loading, wakeTime, alarms, invite, waiting, home }
  private var route: Route {
    guard model.token != nil else { return .onboarding }
    guard let state = model.state else { return .loading }
    switch model.setup {
    case .wakeTime: return .wakeTime
    case .alarms: return .alarms
    case .invite: return .invite
    case .done: return state.partner == nil ? .waiting : .home
    }
  }

  var body: some View {
    let code = model.state?.code ?? ""
    ZStack {
      switch route {
      case .onboarding: OnboardingView(model: model).transition(.step)
      case .wakeTime: WakeTimeView(model: model).transition(.step)
      case .alarms: AllowAlarmsView(model: model).transition(.step)
      case .invite: InviteView(model: model, code: code).transition(.step)
      case .waiting: WaitingView(model: model, code: code).transition(.step)
      case .home: HomeView(model: model).transition(.step)
      case .loading:
        VStack(spacing: 16) {
          ProgressView()
          if let error = model.error {
            Text(error).multilineTextAlignment(.center).foregroundStyle(Palette.secondary)
            Button("Try again") { Task { await model.refresh() } }.buttonStyle(SmallPillStyle())
          }
        }
        .padding(24)
        .transition(.opacity)
      }
    }
    .animation(.settle, value: route)
    // The pair is on: the one moment of setup worth feeling.
    .sensoryFeedback(trigger: route) { old, new in new == .home && old != .loading ? .success : nil }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.ground)
    .tint(Palette.violet)
    .fullScreenCover(
      item: Binding(get: { model.replying.map(ReplyTarget.init) }, set: { model.replying = $0?.id })
    ) { _ in
      ReplyView(model: model)
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      guard phase == .active else { return }
      model.reloadLocal()  // before the reply screen opens: it needs to know if a sentence is waiting
      if let pending = UserDefaults.standard.string(forKey: Keys.pendingReply) {
        UserDefaults.standard.removeObject(forKey: Keys.pendingReply)
        model.replying = pending
      }
      Task {
        await model.checkPermissions()
        await model.refresh()
      }
    }
  }
}
