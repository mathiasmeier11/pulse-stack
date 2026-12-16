import PulseStackCore
import UserNotifications

enum Reminders {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// iOS garde 64 rappels au plus : 50 pour les prises (14 jours), 10 pour le stock.
    static func schedule(_ state: AppState, _ profile: Profile, from today: Day, enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        guard enabled else { center.removeAllPendingNotificationRequests(); return }
        var requests: [UNNotificationRequest] = []
        for offset in 0..<14 {
            let day = today.adding(days: offset)
            let moments = Dictionary(grouping: Planner.plan(state, profile, on: day).filter { !$0.taken }, by: \.minutes)
            for (minutes, intakes) in moments.sorted(by: { $0.key < $1.key }) where day.date(minutes: minutes) > Date() {
                requests.append(request("intake-\(day.key)-\(minutes)", intakes[0].slot.title,
                                        intakes.map { "\($0.product.ingredient.title) : \($0.doseText)" }.joined(separator: "\n"), day, minutes))
            }
        }
        requests = Array(requests.prefix(50))
        var stock: [UNNotificationRequest] = []
        let finish = Planner.finishDates(state, profile, today: today)
        for p in state.products where p.isUsable(on: today) {
            if let limit = p.limit {
                let day = limit.adding(days: -30)
                if day > today { stock.append(request("limit-\(p.id)", "À finir en priorité", "\(p.brand) \(p.name) : limite estimée le \(Planner.text(limit)).", day, state.settings.breakfast)) }
            }
            if p.ingredient.worthRebuying, let end = finish[p.id] {
                let day = end.adding(days: -14)
                if day > today { stock.append(request("stock-\(p.id)", "Stock à vérifier", "\(p.brand) \(p.name) sera bientôt terminé.", day, state.settings.breakfast)) }
            }
        }
        if Task.isCancelled { return }
        center.removeAllPendingNotificationRequests()
        for r in requests + stock.prefix(10) { try? await center.add(r) }
    }

    private static func request(_ id: String, _ title: String, _ body: String, _ day: Day, _ minutes: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let when = DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60)
        return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }
}
