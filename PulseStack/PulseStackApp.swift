import SwiftUI
import PulseStackCore

@main
struct PulseStackApp: App {
    @State private var store = AppStore()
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
