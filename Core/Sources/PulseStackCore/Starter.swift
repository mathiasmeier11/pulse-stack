import Foundation

/// Stock de départ. Les quantités restantes et les doses inconnues sont laissées vides plutôt que devinées.
public enum Starter {
    /// Identifiants fixes : charger l'exemple sur deux appareils ne crée pas de doublons iCloud.
    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "5A7C0000-0000-4000-8000-%012d", n))! }

    public static var sessions: [Session] {
        [
            Session(id: id(101), name: "Street workout", focus: .strength, days: [1, 2, 4, 5]),
            Session(id: id(102), name: "Gymnastique artistique", focus: .gymnastics, days: [3]),
            Session(id: id(103), name: "Entraînement du week-end", focus: .strength, days: [6, 7], pickOne: true),
        ]
    }

    public static var products: [Product] {
        [
            Product(id: id(1), name: "BCAA citron", brand: "nu3", ingredient: .bcaa, form: .powder, doseHint: "1 portion", expiry: .lastOfMonth(2026, 9), photo: "seed-bcaa-poudre"),
            Product(id: id(2), name: "EAA tropical", brand: "nu3", ingredient: .eaa, form: .powder, doseHint: "1 portion (4,6 g d'EAA)", expiry: .lastOfMonth(2026, 9), photo: "seed-eaa"),
            Product(id: id(3), name: "Créatine Creapure", brand: "nu3", ingredient: .creatine, form: .powder, expiry: .lastOfMonth(2026, 5), photo: "seed-creatine-nu3"),
            Product(id: id(4), name: "BCAA capsules", brand: "nu3", ingredient: .bcaa, form: .capsule, doseHint: "1 portion (4 g)", expiry: .lastOfMonth(2026, 5), photo: "seed-bcaa-capsules"),
            Product(id: id(5), name: "Designer Whey vanille", brand: "ESN", ingredient: .whey, form: .powder, photo: "seed-whey"),
            Product(id: id(6), name: "Spiruline", brand: "Decathlon", ingredient: .spirulina, form: .tablet, photo: "seed-spiruline"),
            Product(id: id(7), name: "L-Carnitine", brand: "nu3", ingredient: .carnitine, form: .capsule, photo: "seed-carnitine"),
            Product(id: id(8), name: "Sport Biotics", brand: "Sponser", ingredient: .probiotic, form: .capsule, expiry: .lastOfMonth(2026, 11), photo: "seed-biotics"),
            Product(id: id(9), name: "Créatine Creapure", brand: "Inkospor", ingredient: .creatine, form: .capsule, photo: "seed-creatine-inkospor"),
            Product(id: id(10), name: "L-Arginine", brand: "nu3", ingredient: .arginine, form: .capsule, doseHint: "1 portion (2,2 g)", expiry: Day(2026, 12, 30), photo: "seed-arginine"),
            Product(id: id(11), name: "Créatine micronisée", brand: "Optimum Nutrition", ingredient: .creatine, form: .powder, photo: "seed-creatine-on"),
            Product(id: id(12), name: "Collagène hydrolysé", brand: "nu3", ingredient: .collagen, form: .powder, photo: "seed-collagene"),
            Product(id: id(13), name: "Maltodextrin 100", brand: "Sponser", ingredient: .maltodextrin, form: .powder, photo: "seed-maltodextrine"),
        ]
    }
}
