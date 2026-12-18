import Foundation

/// Conseil pour une prise oubliée.
public struct CatchUp: Equatable, Sendable {
    /// Est-ce encore utile aujourd'hui ?
    public var worthIt: Bool
    /// Heure conseillée, en minutes depuis minuit (jamais dans le passé).
    public var minutes: Int
    public var reason: String
}

extension Planner {
    static let lunch = 12 * 60 + 30

    /// Règles fixes : la prise est déplacée, jamais doublée.
    public static func catchUp(_ intake: Intake, _ state: AppState, now: Int) -> CatchUp {
        let s = state.settings
        let i = intake.product.ingredient
        let session = s.session(for: i, on: intake.day)
        let dinner = minutes(.dinner, nil, intake.day, s)
        let meal = [lunch, dinner].first { $0 >= now } ?? now
        let before = session.map { now < $0.start } ?? false
        let running = session.map { now < $0.start + $0.duration } ?? false
        func yes(_ m: Int, _ why: String) -> CatchUp { CatchUp(worthIt: true, minutes: max(m, now), reason: why) }
        func no(_ why: String) -> CatchUp { CatchUp(worthIt: false, minutes: now, reason: why) }

        switch i {
        case .creatine:
            return yes(meal, "L'heure compte peu pour la créatine : c'est la régularité qui fait effet. Prends-la avec ton prochain repas.")
        case .vitaminD, .omega3:
            return yes(meal, "Ça marche aussi bien plus tard, de préférence avec un repas qui contient un peu de gras.")
        case .multivitamin:
            return yes(meal, "L'heure n'a pas d'importance. Prends-les avec ton prochain repas.")
        case .magnesium, .calcium:
            return yes(meal, "L'heure compte peu. Prends-le avec ton prochain repas et un grand verre d'eau, sans doubler demain.")
        case .vitaminB12:
            return yes(meal, "L'heure n'a pas d'importance. Prends-la avec ton prochain repas.")
        case .probiotic:
            return yes(meal, "Tu peux le prendre plus tard dans la journée. Suis l'étiquette pour avant ou pendant le repas.")
        case .carnitine, .spirulina:
            return yes(meal, "L'heure compte peu. Prends-la avec ton prochain repas, ou saute-la : c'est facultatif.")
        case .betaAlanine:
            if intake.slot == .dinner { return yes(now, "Tu peux encore la prendre ce soir.") }
            if now > dinner - 180 { return no("Trop proche de la prise du soir : deux doses rapprochées augmentent les picotements. Reprends normalement ce soir.") }
            return yes(now <= lunch ? lunch : now, "Prends-la maintenant ou à midi, en gardant au moins 3 h avant la prise du soir.")
        case .collagen:
            return before ? yes(now, "Il est encore temps avant ta séance.")
                : yes(meal, "L'avantage de le prendre avant la séance est incertain. Plus tard dans la journée convient aussi.")
        case .whey:
            return yes(now, "Utile tant qu'il te manque des protéines aujourd'hui. Si tu as déjà atteint ton objectif, saute-la.")
        case .eaa, .bcaa:
            return running ? yes(now, "Ta séance n'est pas finie : c'est encore le moment.")
                : no("Ta séance est terminée. Un repas ou une whey apporte déjà ces acides aminés.")
        case .maltodextrin, .electrolytes:
            return running ? yes(now, "Ta séance n'est pas finie : c'est encore utile.")
                : no("Ta séance est terminée. Ton prochain repas et de l'eau suffisent en général.")
        case .arginine:
            return before ? yes(now, "Il est encore temps avant ta séance.") : no("Elle se prend avant l'effort : la rattraper après n'a pas d'intérêt.")
        case .caffeine:
            return before && now < 15 * 60 ? yes(now, "Il est encore temps avant ta séance.") : no("Trop tard : elle risque d'abîmer ton sommeil.")
        case .other:
            return no("Je ne connais pas ce produit : suis la notice. Dans le doute, saute la prise et reprends à l'heure habituelle.")
        }
    }
}
