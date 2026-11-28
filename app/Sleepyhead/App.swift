import SwiftUI
import os

@main
struct SleepyheadApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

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

struct RootView: View {
  private let model = AppModel.shared
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    Group {
      if model.token == nil {
        OnboardingView(model: model)
      } else if let state = model.state {
        if state.partner == nil {
          WaitingView(model: model, code: state.code ?? "")
        } else {
          HomeView(model: model)
        }
      } else {
        VStack(spacing: 16) {
          ProgressView()
          if let error = model.error {
            Text(error).foregroundStyle(.secondary)
            Button("Try again") { Task { await model.refresh() } }
          }
        }
      }
    }
    .tint(.orange)
    .fullScreenCover(
      item: Binding(get: { model.replying.map(ReplyTarget.init) }, set: { model.replying = $0?.id })
    ) { _ in
      ReplyView(model: model)
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      guard phase == .active else { return }
      if let pending = UserDefaults.standard.string(forKey: Keys.pendingReply) {
        UserDefaults.standard.removeObject(forKey: Keys.pendingReply)
        model.replying = pending
      }
      Task { await model.refresh() }
    }
  }
}
