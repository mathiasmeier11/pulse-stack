import Foundation

public struct LabelGuess: Equatable, Sendable {
    public var brand: String?, ingredient: Ingredient?, form: Form?, total: Double?, expiry: Day?
    public init() {}
}

/// Interprète le texte lu sur un pot. Ce ne sont que des propositions, toujours confirmées par l'utilisateur.
public enum LabelParser {
    static let brands = ["nu3": "nu3", "nu³": "nu3", "sponser": "Sponser", "esn": "ESN", "optimum nutrition": "Optimum Nutrition",
                         "inkospor": "Inkospor", "decathlon": "Decathlon", "burgerstein": "Burgerstein", "myprotein": "Myprotein", "conviva": "Conviva"]

    /// L'ordre compte : les noms précis avant les termes génériques.
    static let keywords: [(Ingredient, [String])] = [
        (.betaAlanine, ["beta-alanin", "beta alanin"]),
        (.creatine, ["creatin", "kreatin", "creapure"]),
        (.collagen, ["collagen", "kollagen"]),
        (.maltodextrin, ["maltodextrin"]),
        (.whey, ["whey"]),
        (.eaa, ["eaa"]),
        (.bcaa, ["bcaa"]),
        (.arginine, ["arginin"]),
        (.carnitine, ["carnitin", "carnipure"]),
        (.spirulina, ["spirulin"]),
        (.probiotic, ["biotic", "biotique", "living strains", "lactobacill"]),
        (.omega3, ["omega-3", "omega 3", "omega3"]),
        (.electrolytes, ["electrolyt", "elektrolyt"]),
        (.multivitamin, ["multivitamin", "multi-vitamin", "multi-\nvitamin"]),
        (.vitaminD, ["vitamin d3", "vitamine d3"]),
        (.calcium, ["calcium"]),
        (.magnesium, ["magnesium"]),
        (.vitaminD, ["vitamin d", "vitamine d"]),
        (.caffeine, ["caffein", "cafein", "koffein"]),
    ]

    static func fold(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr"))
    }

    static func matches(_ pattern: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
    }

    static func word(_ w: String, in s: String) -> Bool {
        !matches("(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: w) + "(?![a-z0-9])", s).isEmpty
    }

    public static func parse(_ lines: [String]) -> LabelGuess {
        let text = fold(lines.joined(separator: "\n"))
        var g = LabelGuess()
        g.brand = brands.sorted { $0.key < $1.key }.first { word($0.key, in: text) }?.value
        g.ingredient = keywords.first { k in
            k.1.contains { w in w.count <= 4 ? word(w, in: text) : text.contains(w) }
        }?.0
        if text.contains("gummies") || text.contains("gummibonbon") || text.contains("gommes") { g.form = .gummy }
        else if text.contains("tablett") || text.contains("comprime") { g.form = .tablet }
        else if text.contains("perlen") || text.contains("perles") || text.contains("gelule") { g.form = .capsule }
        else if text.contains("capsule") || text.contains("kapsel") || word("caps", in: text) { g.form = .capsule }
        else if text.contains("tablet") || text.contains("comprime") { g.form = .tablet }
        else if text.contains("powder") || text.contains("poudre") || text.contains("pulver") { g.form = .powder }
        else if let i = g.ingredient, [.whey, .maltodextrin, .collagen].contains(i) { g.form = .powder }

        if let f = g.form, f.portable {
            g.total = matches(#"(\d{2,3})\s*(?:veg\w*\s*)?(?:capsul|kapsel|caps|gelul|perl|brausetablet|tablet|comprim|gumm|stuck|piece)"#, text).compactMap { Double($0[1]) }.max()
        } else {
            // Poids net : le plus grand poids lu, pour écarter les grammes par portion.
            let kg = matches(#"(\d+(?:[.,]\d+)?)\s*kg\b"#, text).compactMap { Double($0[1].replacingOccurrences(of: ",", with: ".")) }.map { $0 * 1000 }
            let gr = matches(#"(\d{2,4})\s*g\b"#, text).compactMap { Double($0[1]) }.filter { $0 >= 50 }
            g.total = (kg + gr).max()
        }
        g.expiry = expiry(lines)
        return g
    }

    /// Reconnaît « 05/2026 », « 11.2026 », « 30.12.2026 ». Mois seul = fin de mois. En cas d'hésitation : la date la plus proche, par prudence.
    public static func expiry(_ lines: [String]) -> Day? {
        var found: [Day] = []
        for line in lines {
            var rest = line
            for m in matches(#"(?<!\d)(\d{1,2})\s*[./-]\s*(\d{1,2})\s*[./-]\s*(20\d{2})(?!\d)"#, line) {
                if let d = valid(Int(m[3])!, Int(m[2])!, Int(m[1])!) { found.append(d) }
                rest = rest.replacingOccurrences(of: m[0], with: " ")
            }
            for m in matches(#"(?<![\d./-])(\d{1,2})\s*[./-]\s*(20\d{2})(?!\d)"#, rest) {
                let month = Int(m[1])!
                if (1...12).contains(month) { found.append(.lastOfMonth(Int(m[2])!, month)) }
            }
        }
        return found.min()
    }

    static func valid(_ y: Int, _ m: Int, _ d: Int) -> Day? {
        guard (1...12).contains(m), d >= 1, d <= Day.lastOfMonth(y, m).day else { return nil }
        return Day(y, m, d)
    }
}
