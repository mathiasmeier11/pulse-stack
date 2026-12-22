import PulseStackCore
import UserNotifications

enum Reminders {
    static let category = "intake"

    /// Boutons sous la notification : tout cocher ou reporter sans ouvrir l'app.
    static func registerActions() {
        UNUserNotificationCenter.current().setNotificationCategories([UNNotificationCategory(
            identifier: category,
            actions: [UNNotificationAction(identifier: "taken", title: "C'est pris ✓", options: [.authenticationRequired]),
                      UNNotificationAction(identifier: "snooze", title: "Dans 30 min")],
            intentIdentifiers: [])])
    }

    static func snooze(_ content: UNNotificationContent) async {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 30 * 60, repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "snooze-\(UUID().uuidString)", content: content, trigger: trigger))
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// iOS garde 64 rappels au plus : 47 pour les prises (14 jours), 3 rappels du soir, 10 pour le stock.
    static func schedule(_ state: AppState, _ profile: Profile, from today: Day, enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        guard enabled else { center.removeAllPendingNotificationRequests(); return }
        var requests: [UNNotificationRequest] = []
        // Une autre app peut se charger des rappels de prise. Ceux du stock restent ici.
        let intakes = !Sharing.otherAppReminds
        for offset in 0..<(intakes ? 14 : 0) {
            let day = today.adding(days: offset)
            let moments = Dictionary(grouping: Planner.plan(state, profile, on: day).filter { !$0.taken }, by: \.minutes)
            for (minutes, intakes) in moments.sorted(by: { $0.key < $1.key }) where day.date(minutes: minutes) > Date() {
                requests.append(request("intake-\(day.key)-\(minutes)", intakes[0].moved ? "À rattraper" : intakes[0].slot.title,
                                        intakes.map { "\($0.product.ingredient.title) : \($0.doseText)" }.joined(separator: "\n"), day, minutes, intake: true))
            }
        }
        requests = Array(requests.prefix(47))
        // Rappel du soir : seulement s'il reste des prises, 30 min après la dernière et pas avant 22 h.
        if intakes, state.settings.eveningReminderOn {
            for offset in 0..<3 {
                let day = today.adding(days: offset)
                let plan = Planner.plan(state, profile, on: day)
                let left = plan.filter { !$0.taken }
                guard !left.isEmpty, let minutes = Planner.eveningMinutes(plan) else { continue }
                guard day.date(minutes: minutes) > Date() else { continue }
                let names = left.map(\.product.ingredient.title)
                requests.append(request("evening-\(day.key)", left.count == 1 ? "Il te reste 1 prise" : "Il te reste \(left.count) prises",
                                        names.joined(separator: ", ") + ". Coche ce que tu as pris, ou saute le reste.", day, minutes))
            }
        }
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
        // Les reports « dans 30 min » sont conservés.
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { !$0.hasPrefix("snooze-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for r in requests + stock.prefix(10) { try? await center.add(r) }
    }

    private static func request(_ id: String, _ title: String, _ body: String, _ day: Day, _ minutes: Int, intake: Bool = false) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if intake {
            content.categoryIdentifier = category
            content.userInfo = ["day": [day.year, day.month, day.day], "minutes": minutes]
        }
        let when = DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60)
        return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }
}
