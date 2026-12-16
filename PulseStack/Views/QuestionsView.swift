import PulseStackCore
import SwiftUI

/// L'app demande elle-même ce qui lui manque, une question à la fois.
struct QuestionsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var later: Set<String> = []
    @State private var value: Double?
    @State private var day = Day(Date())
    @State private var message: String?
    @State private var reading = false

    private var current: Question? { store.questions.first { !later.contains($0.id) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let q = current, let p = store.product(q.productID) {
                    VStack(spacing: 22) {
                        ProductImage(product: p, size: 170)
                        Text("\(p.brand) \(p.name)").foregroundStyle(Theme.muted)
                        Text(title(q, p)).display(.title).multilineTextAlignment(.center)
                        answer(q, p)
                        if let message { Text(message).font(.footnote).foregroundStyle(Theme.yellow) }
                        Button { submit(q, p) } label: { Text("Valider").fontWeight(.bold).frame(maxWidth: .infinity).padding(.vertical, 8) }
                            .buttonStyle(.borderedProminent).foregroundStyle(.black)
                            .disabled(reading || (q.field != .expiry && (value ?? 0) <= 0))
                        Button("Plus tard") { later.insert(q.id); reset() }
                    }
                    .padding(24)
                } else {
                    ContentUnavailableView("C'est tout bon", systemImage: "checkmark.seal.fill", description: Text("Plus aucune question pour l'instant."))
                        .padding(.top, 80)
                }
            }
            .background(Theme.bg)
            .navigationTitle("Questions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    private func title(_ q: Question, _ p: Product) -> String {
        switch q.field {
        case .expiry: return "Quelle est la date de péremption ?"
        case .dose: return p.form == .powder ? "Combien de grammes par portion ?" : "Combien de \(p.form.unit(2)) par jour selon l'étiquette ?"
        case .remaining: return "Combien de \(p.form == .powder ? "grammes" : p.form.unit(2)) reste-t-il, environ ?"
        }
    }

    @ViewBuilder private func answer(_ q: Question, _ p: Product) -> some View {
        if q.field == .expiry {
            VStack(spacing: 14) {
                PhotoButton(onImage: readDate) { Label("Photographier la date", systemImage: "camera.fill") }.buttonStyle(.bordered)
                if reading { ProgressView() }
                ExpiryPicker(day: $day)
                Text("Si seul le mois est imprimé, choisis le dernier jour du mois.").font(.footnote).foregroundStyle(Theme.muted)
            }
            .card()
        } else {
            HStack {
                TextField("0", value: $value, format: .number).keyboardType(.decimalPad).display(.largeTitle).multilineTextAlignment(.center)
                Text(p.form.unit(2)).foregroundStyle(Theme.muted)
            }
            .card()
            if q.field == .dose { Text(p.ingredient.note).font(.footnote).foregroundStyle(Theme.muted) }
        }
    }

    private func readDate(_ image: UIImage) {
        reading = true
        Task {
            if let d = LabelParser.expiry(await LabelReader.lines(in: image)) {
                day = d; message = "Lu : \(Planner.text(d)). Vérifie avant de valider."
            } else { message = "Date illisible. Choisis-la à la main." }
            reading = false
        }
    }

    private func submit(_ q: Question, _ p: Product) {
        let (v, d) = (value, day)
        store.edit(p.id) {
            switch q.field {
            case .expiry: $0.expiry = d
            case .dose: $0.dose = v
            case .remaining: $0.remaining = v
            }
        }
        reset()
    }

    private func reset() { value = nil; day = store.today; message = nil }
}
