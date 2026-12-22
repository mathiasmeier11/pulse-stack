import Foundation
import PulseStackCore

/// Échange avec une autre app de la même équipe, par le groupe d'apps indiqué dans Info.plist.
enum Sharing {
    private static let planKey = "supplements"
    private static let ticksKey = "supplements.ticks"
    private static let remindsKey = "supplements.reminds"

    private static let defaults: UserDefaults? = LaunchOptions.demo || LaunchOptions.fresh ? nil
        : (Bundle.main.object(forInfoDictionaryKey: "SharedAppGroup") as? String).flatMap(UserDefaults.init(suiteName:))

    /// L'autre app donne déjà les rappels de prise : ne pas les répéter.
    static var otherAppReminds: Bool { defaults?.bool(forKey: remindsKey) ?? false }

    static func share(_ state: AppState, _ profile: Profile, today: Day) {
        guard let defaults, let data = try? Planner.shared(state, profile, today: today, app: "Pulse Stack", link: "pulsestack://").encoded() else { return }
        if defaults.data(forKey: planKey) != data { defaults.set(data, forKey: planKey) }
    }

    static func ticks() -> [String: Bool] { defaults?.dictionary(forKey: ticksKey) as? [String: Bool] ?? [:] }

    /// Oublie ce qui vient d'être reporté, sauf ce que l'autre app a changé entre-temps.
    static func clear(_ done: [String: Bool]) {
        let left = ticks().filter { done[$0.key] != $0.value }
        if left.isEmpty { defaults?.removeObject(forKey: ticksKey) } else { defaults?.set(left, forKey: ticksKey) }
    }
}
