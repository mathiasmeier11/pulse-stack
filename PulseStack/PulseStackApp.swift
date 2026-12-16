import SwiftUI
import PulseStackCore
import UserNotifications

@main
struct PulseStackApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let store = AppStore.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
                .onChange(of: phase) { _, new in if new == .active { store.refresh() } }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Reminders.registerActions()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        switch response.actionIdentifier {
        case "snooze": await Reminders.snooze(content)
        case "taken":
            guard let d = content.userInfo["day"] as? [Int], d.count == 3, let minutes = content.userInfo["minutes"] as? Int else { return }
            await AppStore.shared.takeAll(on: Day(d[0], d[1], d[2]), minutes: minutes)
        default: break
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @State private var tab = LaunchOptions.tab

    var body: some View {
        if store.onboarded {
            TabView(selection: $tab) {
                TodayView().tabItem { Label("Aujourd'hui", systemImage: "checkmark.circle.fill") }.tag(0)
                WeekView().tabItem { Label("Semaine", systemImage: "calendar") }.tag(1)
                StockView().tabItem { Label("Stock", systemImage: "square.stack.3d.up.fill") }.tag(2)
                SettingsView().tabItem { Label("Réglages", systemImage: "slider.horizontal.3") }.tag(3)
            }
        } else {
            OnboardingView()
        }
    }
}

/// Options de lancement pour la CI et les captures : `-demo -tab 2`
enum LaunchOptions {
    static var demo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    static var fresh: Bool { ProcessInfo.processInfo.arguments.contains("-fresh") }
    static var tab: Int { UserDefaults.standard.integer(forKey: "tab") }
}
