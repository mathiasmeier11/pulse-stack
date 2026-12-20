import Foundation

public struct Intake: Identifiable, Hashable, Sendable {
    public var day: Day, slot: Slot, minutes: Int, product: Product, dose: Double?, taken: Bool
    public var moved = false
    public var id: String { "\(day.key)-\(slot.rawValue)-\(product.id.uuidString)" }
    public var doseText: String { product.text(for: dose) }
}

public enum AlertKind: Int, Comparable, Sendable {
    case discard, medical, check, wontFinish, finishFirst, rebuy
    public static func < (a: AlertKind, b: AlertKind) -> Bool { a.rawValue < b.rawValue }
}

public struct StockAlert: Identifiable, Hashable, Sendable {
    public var kind: AlertKind, productID: UUID, title: String, detail: String
    public var id: String { "\(kind.rawValue)-\(productID.uuidString)" }
}

public struct HistoryLine: Identifiable, Hashable, Sendable {
    public var title: String, taken: Int, planned: Int
    public var id: String { title }
    public var ratio: Double { planned == 0 ? 1 : Double(taken) / Double(planned) }
}

public struct Suggestion: Identifiable, Hashable, Sendable {
    public var ingredient: Ingredient, reason: String
    public var id: String { ingredient.rawValue }
}

public struct Question: Identifiable, Hashable, Sendable {
    public enum Field: String, Sendable { case expiry, dose, remaining }
    public var productID: UUID, field: Field
    public var id: String { productID.uuidString + field.rawValue }
}

/// Règles fixes et testées : aucune dose n'est inventée par une IA.
public enum Planner {
    static let soonDays = 60
    static let rebuyDays = 14
    /// Jours passés qu'on peut revoir et corriger.
    public static let historyDays = 30
    /// Les prises sautées sont gardées un peu plus longtemps que l'historique.
    public static let keepAdjustmentDays = 45

    /// Ordre d'utilisation dans une famille : EAA avant BCAA, magnésium seul avant calcium (l'inverse si peu de produits laitiers),
    /// forme adaptée au déplacement, puis limite la plus proche.
    static func ordered(_ products: [Product], travelling: Bool, lowDairy: Bool = false) -> [Product] {
        func rank(_ p: Product) -> (Int, Int, Day, String) {
            let secondary: Ingredient = lowDairy ? .magnesium : .calcium
            return (p.ingredient == .bcaa || p.ingredient == secondary ? 1 : 0, travelling && !p.form.portable ? 1 : 0, p.limit ?? Day(9999, 12, 31), p.name)
        }
        return products.sorted { rank($0) < rank($1) }
    }

    static func groupKey(_ p: Product) -> String {
        if let f = p.ingredient.family { return "f-" + f.rawValue }
        return p.ingredient == .other ? p.id.uuidString : p.ingredient.rawValue
    }

    static func groups(_ state: AppState, _ profile: Profile, on day: Day) -> [[Product]] {
        let usable = state.products.filter { $0.planned(on: day) && $0.isUsable(on: day) && profile.warning(for: $0.ingredient) == nil }
        return Dictionary(grouping: usable, by: groupKey).values
            .map { ordered($0, travelling: state.settings.travelling, lowDairy: profile.lowDairy == true) }
    }

    static func applies(_ i: Ingredient, on day: Day, _ s: Settings, _ profile: Profile) -> Bool {
        if i.trainingOnly { return s.session(for: i, on: day) != nil }
        if i == .vitaminD { return isWinter(day) || profile.age == .sixtyPlus }
        return true
    }

    static func isWinter(_ d: Day) -> Bool { d.month >= 10 || d.month <= 4 }

    /// Dose de la prise. La maltodextrine suit la durée : 30 g par heure, 90 g au plus.
    static func dose(_ p: Product, _ session: Session?) -> Double? {
        guard let base = p.dose else { return nil }
        guard p.ingredient == .maltodextrin, p.form == .powder, let session else { return base }
        return min(base * Double(session.duration) / 60, 90)
    }

    static func minutes(_ slot: Slot, _ session: Session?, _ day: Day, _ s: Settings) -> Int {
        let lastMinute = 23 * 60 + 45
        switch slot {
        case .breakfast: return s.breakfast
        case .before: return max(0, (session?.start ?? s.dinner) - 60)
        case .during: return session?.start ?? s.dinner
        case .after: return min(lastMinute, session.map { $0.start + $0.duration } ?? s.dinner)
        case .dinner:
            // Dîner décalé si une séance le recouvre.
            let overlap = s.sessions(on: day).filter { $0.start <= s.dinner && $0.start + $0.duration > s.dinner }.map { $0.start + $0.duration + 15 }.max()
            return min(lastMinute, overlap ?? s.dinner)
        }
    }

    /// Prises du jour, sans celles qui ont été sautées.
    public static func plan(_ state: AppState, _ profile: Profile, on day: Day) -> [Intake] { split(state, profile, on: day).plan }

    /// Prises sautées volontairement ce jour-là.
    public static func dropped(_ state: AppState, _ profile: Profile, on day: Day) -> [Intake] { split(state, profile, on: day).dropped }

    static func split(_ state: AppState, _ profile: Profile, on day: Day) -> (plan: [Intake], dropped: [Intake]) {
        let changes = Dictionary(state.adjustments.filter { $0.day == day }.map { ($0.key, $0) }, uniquingKeysWith: { _, b in b })
        var plan: [Intake] = [], dropped: [Intake] = []
        for var i in base(state, profile, on: day) {
            if let change = changes[adjustmentKey(i)] {
                if let m = change.minutes { i.minutes = m; i.moved = true } else if !i.taken { dropped.append(i); continue }
            }
            plan.append(i)
        }
        func rank(_ i: Intake) -> (Int, Int, Int, String) { (i.minutes, i.slot.rawValue, i.product.ingredient.optional ? 1 : 0, i.product.name) }
        return (plan.sorted { rank($0) < rank($1) }, dropped)
    }

    static func adjustmentKey(_ i: Intake) -> String { Adjustment(day: i.day, slot: i.slot, group: groupKey(i.product), minutes: nil).key }

    /// Déplace la prise ; `minutes` nil = la sauter.
    public static func adjust(_ state: inout AppState, _ i: Intake, to minutes: Int?) {
        restore(&state, i)
        state.adjustments.append(Adjustment(day: i.day, slot: i.slot, group: groupKey(i.product), minutes: minutes))
    }

    public static func restore(_ state: inout AppState, _ i: Intake) {
        let key = adjustmentKey(i)
        state.adjustments.removeAll { $0.key == key }
    }

    /// Ce que le repos retire du planning de ce jour.
    public static func removedByRest(_ state: AppState, _ profile: Profile, on day: Day) -> [Ingredient] {
        var training = state
        training.settings.setRest(false, on: day)
        let kept = Set(plan(state, profile, on: day).map(\.product.ingredient))
        var out: [Ingredient] = []
        for i in plan(training, profile, on: day).map(\.product.ingredient) where !kept.contains(i) && !out.contains(i) { out.append(i) }
        return out
    }

    static func base(_ state: AppState, _ profile: Profile, on day: Day) -> [Intake] {
        let byID = Dictionary(state.products.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [Intake] = []
        // Ce qui a été pris reste affiché, même si le pot est vide ou si les réglages changent.
        var done: Set<String> = []
        for l in state.logs where l.day == day {
            guard let p = byID[l.productID] else { continue }
            let session = state.settings.session(for: p.ingredient, on: day) ?? state.settings.scheduled(on: day).first
            out.append(Intake(day: day, slot: l.slot, minutes: minutes(l.slot, session, day, state.settings), product: p, dose: l.amount ?? dose(p, session), taken: true))
            done.insert("\(groupKey(p))-\(l.slot.rawValue)")
        }
        for group in groups(state, profile, on: day) {
            guard let p = group.first, applies(p.ingredient, on: day, state.settings, profile) else { continue }
            let session = p.ingredient.trainingOnly ? state.settings.session(for: p.ingredient, on: day) : nil
            for slot in p.ingredient.slots where !done.contains("\(groupKey(p))-\(slot.rawValue)") {
                out.append(Intake(day: day, slot: slot, minutes: minutes(slot, session, day, state.settings), product: p, dose: dose(p, session), taken: false))
            }
        }
        return out
    }

    /// Prises en retard : non cochées une heure après l'heure prévue.
    public static func late(_ plan: [Intake], now minutes: Int) -> [Intake] {
        plan.filter { !$0.taken && $0.minutes + 60 <= minutes }
    }

    /// Jours d'affilée avec au moins une prise essentielle. Aujourd'hui ne casse pas la série tant qu'il n'est pas fini.
    public static func streak(_ state: AppState, today: Day) -> Int {
        let essential = Set(state.products.filter { !$0.ingredient.optional }.map(\.id))
        let days = Set(state.logs.filter { essential.contains($0.productID) }.map(\.day))
        var day = days.contains(today) ? today : today.adding(days: -1)
        var n = 0
        while days.contains(day) { n += 1; day = day.adding(days: -1) }
        return n
    }

    /// Coche ou décoche une prise et met le stock à jour.
    public static func toggle(_ state: inout AppState, _ intake: Intake) {
        let index = state.products.firstIndex { $0.id == intake.product.id }
        if let l = state.logs.firstIndex(where: { $0.day == intake.day && $0.slot == intake.slot && $0.productID == intake.product.id }) {
            let log = state.logs.remove(at: l)
            if let index, let left = state.products[index].remaining { state.products[index].remaining = left + (log.amount ?? 0) }
        } else {
            var amount: Double?
            if let index, let left = state.products[index].remaining, let dose = intake.dose {
                amount = min(left, dose)
                state.products[index].remaining = left - amount!
            }
            state.logs.append(Log(day: intake.day, slot: intake.slot, productID: intake.product.id, amount: amount))
        }
    }

    /// Consommation moyenne par jour, sur la semaine à venir.
    static func dailyUse(_ p: Product, _ s: Settings, _ profile: Profile, from day: Day) -> Double {
        (0..<7).map { offset -> Double in
            let d = day.adding(days: offset)
            guard applies(p.ingredient, on: d, s, profile), let amount = dose(p, s.session(for: p.ingredient, on: d)) else { return 0 }
            return amount * Double(p.ingredient.slots.count)
        }.reduce(0, +) / 7
    }

    /// Date de fin estimée de chaque pot, les pots d'une même famille étant utilisés l'un après l'autre.
    public static func finishDates(_ state: AppState, _ profile: Profile, today: Day) -> [UUID: Day] {
        var out: [UUID: Day] = [:]
        for group in groups(state, profile, on: today) {
            var start = today
            for p in group {
                let daily = dailyUse(p, state.settings, profile, from: today)
                guard let left = p.remaining, daily > 0 else { break }
                let days = Int(min((left / daily - 1e-9).rounded(.up), 36500))
                start = start.adding(days: days)
                out[p.id] = start
                if let limit = p.limit, start > limit { start = limit } // le reste sera jeté
            }
        }
        return out
    }

    public static func alerts(_ state: AppState, _ profile: Profile, today: Day) -> [StockAlert] {
        var out: [StockAlert] = []
        let finish = finishDates(state, profile, today: today)
        func add(_ k: AlertKind, _ p: Product, _ title: String, _ detail: String) {
            out.append(StockAlert(kind: k, productID: p.id, title: title, detail: detail))
        }
        for p in state.products where !p.discarded && p.remaining != 0 {
            if let limit = p.limit, today > limit {
                add(.discard, p, "À jeter", "Limite d'utilisation estimée dépassée (\(text(limit))).")
                continue
            }
            if p.inPlan, let why = profile.warning(for: p.ingredient) { add(.medical, p, "Retiré du planning", why) }
            if p.needsCheck(on: today) {
                add(.check, p, "À contrôler", "Date imprimée dépassée. Vérifie l'odeur, la couleur et la texture.")
            }
            if let limit = p.limit {
                if let end = finish[p.id], end > limit {
                    add(.wontFinish, p, "Tu ne finiras pas à temps", "Fin prévue le \(text(end)), limite estimée le \(text(limit)).")
                } else if today.days(until: limit) <= soonDays {
                    add(.finishFirst, p, "À finir en priorité", "Limite estimée : \(text(limit)).")
                }
            }
        }
        // Achat : seulement si c'est le dernier pot utile de la famille.
        for group in groups(state, profile, on: today) {
            guard let last = group.last, last.ingredient.worthRebuying, dailyUse(last, state.settings, profile, from: today) > 0 else { continue }
            let ends = group.map { p -> Day? in
                switch (finish[p.id], p.limit) {
                case let (f?, l?): return min(f, l)
                case let (f, l): return f ?? l
                }
            }
            if ends.contains(where: { $0 == nil }) { continue }
            let end = ends.compactMap { $0 }.max()!
            if today.days(until: end) <= rebuyDays { add(.rebuy, last, "À racheter", "Stock utilisable jusqu'au \(text(end)).") }
        }
        return out.sorted { ($0.kind, $0.id) < ($1.kind, $1.id) }
    }

    /// Ce qui manque, seulement quand les preuves sont solides.
    public static func suggestions(_ state: AppState, _ profile: Profile, today: Day) -> [Suggestion] {
        func has(_ i: Ingredient) -> Bool { state.products.contains { $0.ingredient == i && $0.isUsable(on: today) } }
        var out: [Suggestion] = []
        func suggest(_ i: Ingredient, _ prefix: String = "") {
            if !has(i) && profile.warning(for: i) == nil { out.append(.init(ingredient: i, reason: prefix + i.note)) }
        }
        if isWinter(today) || profile.age == .sixtyPlus { suggest(.vitaminD) }
        if profile.diet != .omnivore { suggest(.omega3) }
        if profile.diet == .vegan { suggest(.vitaminB12) }
        if profile.lowDairy == true { suggest(.calcium) }
        if profile.goals.contains(.performance) {
            suggest(.creatine)
            if state.settings.sessions.contains(where: { $0.focus != .flexibility }) { suggest(.betaAlanine, "Facultatif. ") }
            if state.settings.sessions.contains(where: { $0.focus == .running && $0.duration >= 90 }) { suggest(.maltodextrin) }
        }
        return out
    }

    /// Ce que l'app doit demander elle-même, un pot à la fois, en commençant par ce qui sert au planning.
    public static func questions(_ state: AppState) -> [Question] {
        state.products.filter { !$0.discarded && $0.remaining != 0 }
            .sorted { ($0.inPlan ? 0 : 1, $0.name, $0.id.uuidString) < ($1.inPlan ? 0 : 1, $1.name, $1.id.uuidString) }
            .flatMap { p -> [Question] in
                var f: [Question.Field] = []
                if p.expiry == nil { f.append(.expiry) }
                if p.dose == nil { f.append(.dose) }
                if p.remaining == nil { f.append(.remaining) }
                return f.map { Question(productID: p.id, field: $0) }
            }
    }

    /// Part des prises cochées par complément, des jours passés seulement (aujourd'hui n'est pas fini).
    /// Commence au premier jour coché : avant, l'app n'était pas utilisée. Jours de repos et prises sautées exclus.
    public static func history(_ state: AppState, _ profile: Profile, today: Day, days: Int = historyDays) -> [HistoryLine] {
        guard let first = state.logs.map(\.day).min() else { return [] }
        var start = today.adding(days: -days)
        if first > start { start = first }
        var lines: [String: HistoryLine] = [:]
        var day = start
        while day < today {
            for i in plan(state, profile, on: day) {
                let title = i.product.ingredient == .other ? i.product.name : i.product.ingredient.title
                var line = lines[title] ?? HistoryLine(title: title, taken: 0, planned: 0)
                line.planned += 1
                if i.taken { line.taken += 1 }
                lines[title] = line
            }
            day = day.adding(days: 1)
        }
        return lines.values.sorted { ($0.ratio, $0.title) < ($1.ratio, $1.title) }
    }

    public static func text(_ d: Day) -> String { String(format: "%02d.%02d.%04d", d.day, d.month, d.year) }
}
