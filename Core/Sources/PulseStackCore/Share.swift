import Foundation

/// Ce que Pulse Stack partage avec une autre app de la même équipe : le planning des jours à venir, déjà calculé.
/// Le profil santé n'en fait jamais partie.
public struct SharedPlan: Codable, Equatable, Sendable {
    public struct Dose: Codable, Equatable, Sendable {
        public var id: String, date: Date, moment: String, product: String, amount: String, taken: Bool
    }
    public struct Stock: Codable, Equatable, Sendable {
        public var product: String, remaining: String?, lastsUntil: Date?, isLow: Bool, planned: Bool
    }
    public var version = 1
    public var app: String
    public var link: String
    public var validUntil: Date
    public var dayStartHour: Int
    public var doses: [Dose]
    public var recaps: [Date]
    public var stock: [Stock]

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }
}

extension Planner {
    static let sharedDays = 14
    static let recapDays = 3

    /// Heure du rappel du soir : 30 min après la dernière prise et pas avant 22 h. nil s'il n'y a rien ce jour-là.
    public static func eveningMinutes(_ plan: [Intake]) -> Int? {
        plan.map(\.minutes).max().map { min(max(22 * 60, $0 + 30), 23 * 60 + 50) }
    }

    public static func shared(_ state: AppState, _ profile: Profile, today: Day, app: String, link: String, calendar: Calendar = .current) -> SharedPlan {
        let startHour = state.settings.dayStartHour
        let days = (0..<sharedDays).map { day -> (day: Day, plan: [Intake]) in
            let day = today.adding(days: day)
            return (day, plan(state, profile, on: day))
        }
        let low = Set(alerts(state, profile, today: today).filter { $0.kind == .rebuy }.map(\.productID))
        let finish = finishDates(state, profile, today: today)
        let used = groups(state, profile, on: today).flatMap { $0 }
        let usedIDs = Set(used.map(\.id))
        let others = state.products.filter { !$0.discarded && $0.remaining != 0 && !usedIDs.contains($0.id) }
        func stock(_ products: [Product], planned: Bool) -> [SharedPlan.Stock] {
            products.map { p in
                SharedPlan.Stock(product: fullName(p), remaining: p.remaining.map { p.text(for: $0) },
                                 lastsUntil: finish[p.id]?.date(calendar: calendar), isLow: low.contains(p.id), planned: planned)
            }.sorted { $0.product < $1.product }
        }
        return SharedPlan(
            app: app, link: link,
            validUntil: today.adding(days: sharedDays).date(minutes: startHour * 60, calendar: calendar),
            dayStartHour: startHour,
            doses: days.flatMap { day, plan in
                plan.map { SharedPlan.Dose(id: $0.id, date: day.date(minutes: $0.minutes, calendar: calendar), moment: $0.slot.title,
                                           product: fullName($0.product), amount: $0.doseText, taken: $0.taken) }
            },
            recaps: state.settings.eveningReminderOn
                ? days.prefix(recapDays).compactMap { day, plan in eveningMinutes(plan).map { day.date(minutes: $0, calendar: calendar) } } : [],
            stock: stock(used, planned: true) + stock(others, planned: false))
    }

    static func fullName(_ p: Product) -> String { p.brand.isEmpty ? p.name : "\(p.name) (\(p.brand))" }

    /// Reporte ce qui a été coché ou décoché dans l'autre app. Un identifiant inconnu est ignoré.
    public static func apply(_ ticks: [String: Bool], to state: inout AppState, _ profile: Profile) {
        for (id, taken) in ticks.sorted(by: { $0.key < $1.key }) {
            guard let intake = intake(id, state, profile), intake.taken != taken else { continue }
            toggle(&state, intake)
        }
    }

    /// Retrouve une prise par son identifiant, même si elle a quitté le planning entre-temps (pot changé, séance annulée).
    static func intake(_ id: String, _ state: AppState, _ profile: Profile) -> Intake? {
        // « 2026-12-22-0-UUID »
        let parts = id.split(separator: "-", maxSplits: 4).map(String.init)
        guard parts.count == 5, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m), let d = Int(parts[2]), (1...31).contains(d),
              let slot = Int(parts[3]).flatMap(Slot.init(rawValue:)), let productID = UUID(uuidString: parts[4]),
              let product = state.products.first(where: { $0.id == productID })
        else { return nil }
        let day = Day(y, m, d)
        return plan(state, profile, on: day).first { $0.id == id }
            ?? Intake(day: day, slot: slot, minutes: 0, product: product, dose: product.dose, taken: false)
    }
}
