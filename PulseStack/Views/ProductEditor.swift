import PulseStackCore
import SwiftUI

struct ProductEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var product: Product
    var isNew: Bool
    @State private var photo: UIImage?
    @State private var reading = false
    @State private var message: String?
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                Section {
                    HStack { Spacer(); preview; Spacer() }.listRowBackground(Color.clear)
                    PhotoButton(onImage: { read($0, front: true) }) { Label("1. Photo de l'avant", systemImage: "camera.fill") }
                    PhotoButton(onImage: { read($0, front: false) }) { Label("2. Photo du dos ou de la date", systemImage: "text.viewfinder") }
                    if reading { HStack { ProgressView(); Text("Lecture de l'étiquette…") } }
                    if let message { Text(message).font(.footnote).foregroundStyle(Theme.yellow) }
                }
                Section("Produit") {
                    TextField("Nom", text: $product.name)
                    TextField("Marque", text: $product.brand)
                    Picker("Type", selection: $product.ingredient) { ForEach(Ingredient.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Picker("Forme", selection: $product.form) { ForEach(PulseStackCore.Form.allCases, id: \.self) { Text($0.title).tag($0) } }
                }
                Section {
                    LabeledContent("Par prise (\(product.form.unit(2)))") { number($product.dose) }
                    LabeledContent("Reste (\(product.form.unit(2)))") { number($product.remaining) }
                    Toggle("Dans le planning", isOn: $product.inPlan)
                } header: { Text("Quantités") } footer: { Text(product.ingredient.note) }
                Section {
                    Toggle("Date connue", isOn: Binding(get: { product.expiry != nil }, set: { product.expiry = $0 ? (product.expiry ?? store.today) : nil }))
                    if product.expiry != nil { ExpiryPicker(day: Binding(get: { product.expiry ?? store.today }, set: { product.expiry = $0 })) }
                    Toggle("« Jusqu'au » ou médicament", isOn: $product.strictDate)
                    if let limit = product.limit { LabeledContent("Limite d'utilisation estimée", value: Planner.text(limit)) }
                } header: { Text("Péremption") } footer: {
                    Text("Si seul le mois est imprimé, choisis le dernier jour du mois. La marge après la date est une estimation prudente, valable pour un produit sec et d'aspect normal.")
                }
                if !isNew {
                    Section {
                        Button(product.discarded ? "Remettre en stock" : "Marquer comme jeté") { product.discarded.toggle() }
                        Button("Supprimer", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .pulseForm()
            .navigationTitle(isNew ? "Nouveau complément" : "Complément")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }.disabled(product.name.trimmingCharacters(in: .whitespaces).isEmpty || reading)
                }
            }
            .onChange(of: product.ingredient) { old, new in
                if product.inPlan == store.plannedByDefault(old) { product.inPlan = store.plannedByDefault(new) }
                if product.form == .powder && product.dose == old.powderDose { product.dose = new.powderDose }
            }
            .onChange(of: product.form) { old, new in
                // Une dose en grammes n'a pas de sens en capsules.
                if old != new { product.dose = new == .powder ? product.ingredient.powderDose : nil }
            }
            .confirmationDialog("Supprimer ce pot et son historique ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) { store.delete(product.id); dismiss() }
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let photo { Image(uiImage: photo).resizable().scaledToFill().frame(width: 150, height: 150).clipShape(RoundedRectangle(cornerRadius: 30)) }
        else { ProductImage(product: product, size: 150) }
    }

    private func number(_ value: Binding<Double?>) -> some View {
        TextField("?", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
    }

    private func read(_ image: UIImage, front: Bool) {
        if front { photo = image }
        reading = true
        message = nil
        Task {
            let guess = LabelParser.parse(await LabelReader.lines(in: image))
            apply(guess)
            reading = false
        }
    }

    /// Ne remplace que les champs vides, sauf la date, toujours proposée.
    private func apply(_ g: LabelGuess) {
        var found: [String] = []
        if let i = g.ingredient, product.ingredient == .other {
            product.ingredient = i
            product.inPlan = store.plannedByDefault(i)
            if product.name.isEmpty { product.name = i.title }
            found.append("type")
        }
        if let f = g.form, isNew, f != product.form { product.form = f; found.append("forme") }
        if let b = g.brand, product.brand.isEmpty { product.brand = b; found.append("marque") }
        if let t = g.total, product.remaining == nil { product.remaining = t; found.append("quantité du pot plein") }
        if let e = g.expiry { product.expiry = e; found.append("date \(Planner.text(e))") }
        message = found.isEmpty ? "Rien de lisible. Réessaie plus près, ou saisis à la main." : "Lu : \(found.joined(separator: ", ")). Vérifie avant d'enregistrer."
    }

    private func save() {
        store.put(product)
        if let photo { store.setPhoto(photo, for: product.id) }
        dismiss()
    }
}

struct ExpiryPicker: View {
    @Binding var day: Day
    var body: some View {
        DatePicker("Date imprimée", selection: Binding(get: { day.date() }, set: { day = Day($0) }), displayedComponents: .date)
            .environment(\.locale, Locale(identifier: "fr_CH"))
    }
}
