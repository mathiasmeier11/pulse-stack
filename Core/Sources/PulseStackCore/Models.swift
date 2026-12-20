import Foundation

/// Produits qui font double emploi : un seul pot à la fois par famille.
public enum Family: String, Codable, Sendable { case creatine, aminos, magnesium }

public enum Slot: Int, Codable, CaseIterable, Comparable, Sendable {
    case breakfast, before, during, after, dinner
    public var title: String {
        switch self {
        case .breakfast: return "Petit-déjeuner"
        case .before: return "Avant l'entraînement"
        case .during: return "Pendant"
        case .after: return "Après l'entraînement"
        case .dinner: return "Dîner"
        }
    }
    public static func < (a: Slot, b: Slot) -> Bool { a.rawValue < b.rawValue }
}

public enum Form: String, Codable, CaseIterable, Sendable {
    case powder, capsule, tablet, gummy, liquid
    public var title: String {
        switch self {
        case .powder: return "Poudre"
        case .capsule: return "Capsules"
        case .tablet: return "Comprimés"
        case .gummy: return "Gommes"
        case .liquid: return "Liquide"
        }
    }
    public func unit(_ n: Double) -> String {
        let many = n >= 2
        switch self {
        case .powder: return "g"
        case .capsule: return many ? "capsules" : "capsule"
        case .tablet: return many ? "comprimés" : "comprimé"
        case .gummy: return many ? "gommes" : "gomme"
        case .liquid: return "ml"
        }
    }
    /// Facile à emporter
    public var portable: Bool { self == .capsule || self == .tablet || self == .gummy }
}

public enum Ingredient: String, Codable, CaseIterable, Sendable {
    case creatine, whey, maltodextrin, probiotic, collagen, eaa, bcaa
    case arginine, carnitine, spirulina, vitaminD, omega3, betaAlanine, vitaminB12, electrolytes, caffeine, other
    case multivitamin, magnesium, calcium

    public var title: String {
        switch self {
        case .creatine: return "Créatine"
        case .whey: return "Whey"
        case .maltodextrin: return "Maltodextrine"
        case .probiotic: return "Probiotiques"
        case .collagen: return "Collagène"
        case .eaa: return "EAA"
        case .bcaa: return "BCAA"
        case .arginine: return "L-Arginine"
        case .carnitine: return "L-Carnitine"
        case .spirulina: return "Spiruline"
        case .vitaminD: return "Vitamine D3"
        case .omega3: return "Oméga-3"
        case .betaAlanine: return "Bêta-alanine"
        case .vitaminB12: return "Vitamine B12"
        case .electrolytes: return "Électrolytes"
        case .multivitamin: return "Multivitamines"
        case .magnesium: return "Magnésium"
        case .calcium: return "Calcium + magnésium"
        case .caffeine: return "Caféine"
        case .other: return "Autre"
        }
    }

    public var family: Family? {
        switch self {
        case .creatine: return .creatine
        case .eaa, .bcaa: return .aminos
        case .magnesium, .calcium: return .magnesium
        default: return nil
        }
    }

    /// Marge maximale (mois) après une date « de préférence avant », pour un produit sec d'aspect normal.
    /// Estimations prudentes, PAS des normes. Dans le doute : 0.
    public var marginMonths: Int {
        switch self {
        case .creatine, .maltodextrin: return 18
        case .bcaa: return 9
        case .eaa, .arginine, .carnitine, .collagen: return 6
        case .whey, .spirulina: return 3
        case .probiotic: return 2
        case .vitaminD, .omega3, .betaAlanine, .vitaminB12, .electrolytes, .caffeine, .other, .multivitamin, .magnesium, .calcium: return 0
        }
    }

    /// Dose par prise, en grammes de poudre. nil = suivre l'étiquette.
    public var powderDose: Double? {
        switch self {
        case .creatine: return 5
        case .whey, .maltodextrin: return 30
        case .collagen: return 10
        case .betaAlanine: return 1.6
        default: return nil
        }
    }

    public var slots: [Slot] {
        switch self {
        case .creatine, .probiotic, .vitaminD, .omega3, .vitaminB12, .multivitamin, .carnitine, .spirulina, .other: return [.breakfast]
        case .collagen, .arginine, .caffeine: return [.before]
        case .eaa, .bcaa, .maltodextrin, .electrolytes: return [.during]
        case .whey: return [.after]
        case .betaAlanine: return [.breakfast, .dinner]
        case .magnesium, .calcium: return [.dinner]
        }
    }

    public var trainingOnly: Bool { slots.contains { $0 == .before || $0 == .during || $0 == .after } }

    public var optional: Bool {
        switch self {
        case .creatine, .probiotic, .vitaminD, .omega3, .betaAlanine, .vitaminB12, .maltodextrin: return false
        default: return true
        }
    }

    /// Entre dans le planning sans action de l'utilisateur.
    public var plannedByDefault: Bool {
        switch self {
        case .arginine, .carnitine, .spirulina, .caffeine, .calcium, .other: return false
        default: return true
        }
    }

    /// Mérite une alerte d'achat quand le stock se termine.
    public var worthRebuying: Bool {
        switch self {
        case .creatine, .whey, .maltodextrin, .vitaminD, .omega3, .betaAlanine, .vitaminB12: return true
        default: return false
        }
    }

    public var note: String {
        switch self {
        case .creatine: return "3 à 5 g par jour au total, toutes formes confondues. Signale-la avant une prise de sang : elle peut élever la créatinine."
        case .whey: return "Seulement s'il te manque des protéines dans la journée."
        case .maltodextrin: return "30 à 60 g par heure d'effort, pour les séances de 90 min et plus."
        case .probiotic: return "Efficacité en baisse après la date : à finir vite."
        case .collagen: return "Facultatif. Preuves limitées pour les tendons, disputées pour la peau."
        case .eaa: return "Facultatif si tu manges assez de protéines. Contient déjà les BCAA."
        case .bcaa: return "Facultatif. Jamais en même temps que les EAA."
        case .arginine: return "Peu utile ici. À éviter sans avis médical avec un traitement pour la tension ou le cœur."
        case .carnitine: return "Bénéfice sportif faible. Dose de l'étiquette."
        case .spirulina: return "Pas une source fiable de vitamine B12. Dose de l'étiquette."
        case .vitaminD: return "600 UI par jour en hiver, 800 UI toute l'année dès 60 ans (recommandation suisse). À prendre avec un repas."
        case .omega3: return "250 à 500 mg d'EPA + DHA par jour si tu manges peu de poisson. L'huile d'algue convient."
        case .betaAlanine: return "3,2 g par jour en deux prises, au moins 4 semaines. Les picotements sont bénins."
        case .vitaminB12: return "Nécessaire si tu manges végane. Dose de l'étiquette."
        case .electrolytes: return "Utile si tu transpires beaucoup pendant un effort long. Sinon, l'eau suffit. Respecte le maximum de l'étiquette."
        case .multivitamin: return "Facultatif si tu manges varié. Contient souvent déjà de la vitamine D et de la B12."
        case .magnesium: return "Facultatif. Au-delà de 250 mg par jour en complément, il peut donner la diarrhée. Un demi-comprimé de 375 mg en apporte environ 190."
        case .calcium: return "Utile seulement si tu manges peu de produits laitiers. Jamais le même jour que le magnésium seul."
        case .caffeine: return "Environ 3 mg par kg, sans dépasser 200 mg par prise. Pas le soir : réserve-la aux compétitions ou aux séances en journée."
        case .other: return "Suis la dose de l'étiquette."
        }
    }
}

public struct Product: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var brand: String
    public var ingredient: Ingredient
    public var form: Form
    /// Quantité par prise, dans l'unité de la forme (g, capsules…). nil = à compléter.
    public var dose: Double?
    /// Repli affiché tant que la dose exacte manque, p. ex. « 1 portion (4 g) ».
    public var doseHint: String
    public var remaining: Double?
    public var expiry: Day?
    /// « À consommer jusqu'au » ou médicament : aucune marge.
    public var strictDate: Bool
    /// Dernier contrôle d'odeur et de texture validé.
    public var checkedOn: Day?
    public var inPlan: Bool
    public var discarded: Bool
    public var photo: String?
    /// Jour où le pot est entré dans le planning : il n'apparaît pas, non coché, sur les jours d'avant. nil = depuis toujours.
    public var planSince: Day?

    public init(id: UUID = UUID(), name: String, brand: String = "", ingredient: Ingredient, form: Form,
                dose: Double? = nil, doseHint: String = "", remaining: Double? = nil, expiry: Day? = nil,
                strictDate: Bool = false, checkedOn: Day? = nil, inPlan: Bool? = nil, discarded: Bool = false, photo: String? = nil, planSince: Day? = nil) {
        self.id = id; self.name = name; self.brand = brand; self.ingredient = ingredient; self.form = form
        self.dose = dose ?? (form == .powder ? ingredient.powderDose : nil)
        self.doseHint = doseHint; self.remaining = remaining; self.expiry = expiry
        self.strictDate = strictDate; self.checkedOn = checkedOn
        self.inPlan = inPlan ?? ingredient.plannedByDefault
        self.discarded = discarded; self.photo = photo; self.planSince = planSince
    }

    /// Fait partie du planning ce jour-là.
    public func planned(on day: Day) -> Bool { inPlan && (planSince.map { $0 <= day } ?? true) }

    /// Dernier jour d'utilisation estimé.
    public var limit: Day? {
        guard let expiry else { return nil }
        return strictDate || form == .liquid ? expiry : expiry.adding(months: ingredient.marginMonths)
    }

    public func isUsable(on day: Day) -> Bool {
        if discarded || remaining == 0 { return false }
        if let limit, day > limit { return false }
        return true
    }

    /// Date imprimée dépassée sans contrôle validé depuis.
    public func needsCheck(on day: Day) -> Bool {
        guard let expiry, day > expiry, isUsable(on: day) else { return false }
        return (checkedOn ?? Day(1, 1, 1)) <= expiry
    }

    public var doseText: String { text(for: dose) }

    public func text(for dose: Double?) -> String {
        if let dose { return "\(Self.number(dose)) \(form.unit(dose))" }
        return doseHint.isEmpty ? "Dose de l'étiquette" : doseHint
    }

    public static func number(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(r).replacingOccurrences(of: ".", with: ",")
    }
}

public enum Focus: String, Codable, CaseIterable, Sendable {
    case strength, gymnastics, flexibility, agility, running, cardio, other
    public var title: String {
        switch self {
        case .strength: return "Musculaire"
        case .gymnastics: return "Gymnastique"
        case .flexibility: return "Souplesse"
        case .agility: return "Agilité"
        case .running: return "Course"
        case .cardio: return "Cardio"
        case .other: return "Autre"
        }
    }

    /// Compléments qui ont un sens autour de ce type de séance.
    func supports(_ i: Ingredient) -> Bool {
        switch i {
        case .eaa, .bcaa, .arginine: return self == .strength || self == .gymnastics
        case .whey, .collagen, .caffeine: return self != .flexibility
        case .maltodextrin: return self != .flexibility
        case .electrolytes: return self != .flexibility
        default: return true
        }
    }
}

/// Sports proposés au questionnaire. Le type d'effort est prérempli et reste modifiable.
public enum Sport {
    public static let presets: [(name: String, focus: Focus)] = [
        ("Street workout", .strength), ("Musculation", .strength), ("Gymnastique artistique", .gymnastics),
        ("Course à pied", .running), ("Vélo", .cardio), ("Natation", .cardio), ("Escalade", .strength),
        ("Parkour", .agility), ("Sport collectif", .agility), ("Arts martiaux", .agility), ("HIIT", .cardio),
        ("Yoga", .flexibility), ("Souplesse", .flexibility),
    ]
}

/// Un entraînement récurrent, entièrement configurable.
public struct Session: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var focus: Focus
    /// 1 = lundi … 7 = dimanche
    public var days: Set<Int>
    /// Un seul des jours cochés, à choisir chaque semaine (ex. samedi OU dimanche).
    public var pickOne: Bool
    public var start: Int
    public var duration: Int

    public init(id: UUID = UUID(), name: String, focus: Focus, days: Set<Int>, pickOne: Bool = false, start: Int = 18 * 60, duration: Int = 90) {
        self.id = id; self.name = name; self.focus = focus; self.days = days
        self.pickOne = pickOne; self.start = start; self.duration = duration
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var sessions: [Session] = []
    /// « lundi de la semaine|séance » → jour choisi
    public var choices: [String: Int] = [:]
    /// « jour|séance » annulées
    public var skipped: Set<String> = []
    public var breakfast = 7 * 60 + 30
    public var dinner = 19 * 60 + 30
    /// En déplacement : capsules d'abord.
    public var travelling = false
    // Champs ajoutés après la première version : toujours optionnels, pour relire les anciennes données.
    /// Heure à laquelle commence une nouvelle journée. nil = 4 h.
    public var dayStart: Int?
    /// Rappel du soir s'il reste des prises. nil = activé.
    public var eveningReminder: Bool?
    /// « jour|séance » marquées comme compétition.
    public var competitions: Set<String>?
    public init() {}

    public var dayStartHour: Int { dayStart ?? 4 }
    public var eveningReminderOn: Bool { eveningReminder ?? true }

    public func isCompetition(_ s: Session, on day: Day) -> Bool { competitions?.contains(Self.key(day, s)) ?? false }

    public mutating func setCompetition(_ on: Bool, _ s: Session, on day: Day) {
        var all = competitions ?? []
        if on { all.insert(Self.key(day, s)) } else { all.remove(Self.key(day, s)) }
        competitions = all.isEmpty ? nil : all
    }

    static func key(_ day: Day, _ s: Session) -> String { "\(day.key)|\(s.id.uuidString)" }

    public func chosenDay(_ s: Session, week day: Day) -> Int? {
        let picked = choices[Self.key(day.monday, s)]
        return picked.flatMap { s.days.contains($0) ? $0 : nil } ?? s.days.min()
    }

    public mutating func choose(_ weekday: Int, for s: Session, week day: Day) { choices[Self.key(day.monday, s)] = weekday }

    public func isSkipped(_ s: Session, on day: Day) -> Bool { skipped.contains(Self.key(day, s)) }

    public mutating func setSkipped(_ on: Bool, _ s: Session, on day: Day) {
        if on { skipped.insert(Self.key(day, s)) } else { skipped.remove(Self.key(day, s)) }
    }

    /// Jour normalement entraîné, mais déclaré sans entraînement.
    public func isRest(on day: Day) -> Bool {
        let all = scheduled(on: day)
        return !all.isEmpty && all.allSatisfy { isSkipped($0, on: day) }
    }

    public mutating func setRest(_ on: Bool, on day: Day) {
        for s in scheduled(on: day) { setSkipped(on, s, on: day) }
    }

    /// Séances prévues ce jour-là, annulées comprises.
    public func scheduled(on day: Day) -> [Session] {
        sessions.filter { $0.days.contains(day.weekday) && (!$0.pickOne || chosenDay($0, week: day) == day.weekday) }
            .sorted { ($0.start, $0.name) < ($1.start, $1.name) }
    }

    public func sessions(on day: Day) -> [Session] { scheduled(on: day).filter { !isSkipped($0, on: day) } }

    /// La séance la plus longue compatible avec l'ingrédient.
    func session(for i: Ingredient, on day: Day) -> Session? {
        sessions(on: day).filter { s in
            guard s.focus.supports(i) else { return false }
            switch i {
            case .maltodextrin: return s.duration >= 90
            case .electrolytes: return isCompetition(s, on: day) || s.duration >= (s.focus == .running || s.focus == .cardio ? 90 : 120)
            case .caffeine: return s.start < 15 * 60 // protège le sommeil
            case .whey, .collagen, .eaa, .bcaa, .arginine: return s.duration >= 30
            default: return true
            }
        }.max { ($0.duration, $1.start) < ($1.duration, $0.start) }
    }
}

public enum Condition: String, Codable, CaseIterable, Sendable {
    case kidney, heart, liver, immune, pregnancy, medication
    public var title: String {
        switch self {
        case .kidney: return "Problème de reins"
        case .heart: return "Cœur ou tension"
        case .liver: return "Foie ou vésicule"
        case .immune: return "Immunité affaiblie"
        case .pregnancy: return "Grossesse ou allaitement"
        case .medication: return "Médicaments réguliers"
        }
    }
}

public enum AgeBand: String, Codable, CaseIterable, Sendable {
    case under18, adult, sixtyPlus
    public var title: String {
        switch self {
        case .under18: return "Moins de 18 ans"
        case .adult: return "18 à 59 ans"
        case .sixtyPlus: return "60 ans et plus"
        }
    }
}

public enum Diet: String, Codable, CaseIterable, Sendable {
    case omnivore, noFish, vegetarian, vegan
    public var title: String {
        switch self {
        case .omnivore: return "Viande et poisson"
        case .noFish: return "Viande, sans poisson"
        case .vegetarian: return "Végétarien"
        case .vegan: return "Végane"
        }
    }
}

public enum Goal: String, Codable, CaseIterable, Sendable {
    case performance, health, skin
    public var title: String {
        switch self {
        case .performance: return "Performance"
        case .health: return "Santé"
        case .skin: return "Peau"
        }
    }
}

/// Données personnelles de santé : JAMAIS synchronisées avec iCloud (App Store Review Guideline 5.1.3).
public struct Profile: Codable, Equatable, Sendable {
    public var weight: Double?
    /// cm
    public var height: Double?
    public var age: AgeBand = .adult
    public var diet: Diet = .omnivore
    public var goals: Set<Goal> = [.performance, .health]
    public var conditions: Set<Condition> = []
    public var allergies = ""
    /// Ingrédients bloqués par prudence mais validés par un médecin.
    public var approved: Set<Ingredient> = []
    /// Mange peu de produits laitiers. nil = pas encore demandé.
    public var lowDairy: Bool?
    public init() {}

    /// 1,6 à 2,2 g par kg et par jour
    public var proteinRange: ClosedRange<Int>? {
        guard let weight, age != .under18, !conditions.contains(.kidney) else { return nil }
        return Int((weight * 1.6).rounded())...Int((weight * 2.2).rounded())
    }

    /// Raison de demander un avis médical avant cet ingrédient, sinon nil.
    public func warning(for i: Ingredient) -> String? {
        if approved.contains(i) { return nil }
        let sport: Set<Ingredient> = [.creatine, .eaa, .bcaa, .arginine, .carnitine, .betaAlanine, .caffeine]
        if age == .under18 && sport.contains(i) { return "Déconseillé avant 18 ans sans avis médical." }
        if conditions.contains(.kidney) && [.creatine, .whey, .eaa, .bcaa, .arginine, .collagen, .electrolytes, .vitaminD, .magnesium, .calcium, .multivitamin].contains(i) { return "Reins : demande un avis médical." }
        if conditions.contains(.heart) && [.arginine, .caffeine, .electrolytes, .carnitine, .omega3].contains(i) { return "Cœur ou tension : demande un avis médical." }
        if conditions.contains(.liver) && [.carnitine, .arginine, .spirulina, .creatine].contains(i) { return "Foie : demande un avis médical." }
        if conditions.contains(.immune) && [.probiotic, .spirulina].contains(i) { return "Immunité affaiblie : demande un avis médical." }
        if conditions.contains(.pregnancy) { return "Grossesse ou allaitement : demande un avis médical." }
        if conditions.contains(.medication) { return "Traitement en cours : vérifie les interactions avec ton pharmacien." }
        let a = LabelParser.fold(allergies)
        func hit(_ words: [String]) -> Bool { words.contains { a.contains($0) } }
        if i == .whey && hit(["lait", "milk", "caseine", "lactoserum"]) { return "Allergie au lait signalée." }
        if [.omega3, .collagen].contains(i) && hit(["poisson", "fish", "crustace", "fruits de mer"]) { return "Allergie au poisson signalée : vérifie l'origine." }
        if i == .spirulina && hit(["algue", "spirulin"]) { return "Allergie aux algues signalée." }
        return nil
    }
}

/// Une prise cochée. La quantité est figée pour pouvoir la rendre au stock si on décoche.
public struct Log: Codable, Hashable, Sendable {
    public var day: Day, slot: Slot, productID: UUID, amount: Double?
    public init(day: Day, slot: Slot, productID: UUID, amount: Double?) {
        self.day = day; self.slot = slot; self.productID = productID; self.amount = amount
    }
}

/// Prise oubliée : déplacée à une autre heure, ou sautée si `minutes` est nil. Ne vaut que pour ce jour.
public struct Adjustment: Codable, Hashable, Sendable {
    public var day: Day, slot: Slot, group: String, minutes: Int?
    public var key: String { "\(day.key)-\(slot.rawValue)-\(group)" }
}

public struct AppState: Codable, Sendable {
    public var products: [Product]
    public var settings: Settings
    public var logs: [Log]
    public var adjustments: [Adjustment]
    public init(products: [Product] = [], settings: Settings = Settings(), logs: [Log] = [], adjustments: [Adjustment] = []) {
        self.products = products; self.settings = settings; self.logs = logs; self.adjustments = adjustments
    }
}
