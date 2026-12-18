import PulseStackCore
import SwiftUI

struct StockView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Product?
    @State private var adding: Product?
    @AppStorage("purchasesDone") private var purchasesDone = false

    var body: some View {
        let products = store.state.products
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("MON STOCK").display(.largeTitle)
                    Spacer()
                    Button { adding = Product(name: "", ingredient: .other, form: .powder) } label: { Label("Ajouter", systemImage: "camera.fill").fontWeight(.bold) }
                        .buttonStyle(.borderedProminent).foregroundStyle(.black)
                }
                if !purchasesDone { purchases }
                ForEach(store.alerts) { AlertRow(alert: $0) }
                section("Dans le planning", products.filter { $0.inPlan && !$0.discarded })
                section("Hors planning", products.filter { !$0.inPlan && !$0.discarded })
                if !store.suggestions.isEmpty {
                    Text("Pourrait te manquer").display(.title3).padding(.top, 8)
                    ForEach(store.suggestions) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(s.ingredient.title, systemImage: "cart.fill").fontWeight(.bold).foregroundStyle(Theme.blue)
                            Text(s.reason).font(.subheadline).foregroundStyle(Theme.muted)
                        }
                        .card()
                    }
                }
                section("Jetés", products.filter(\.discarded))
            }
            .padding(20)
        }
        .background(Theme.bg)
        .sheet(item: $editing) { ProductEditor(product: $0, isNew: false) }
        .sheet(item: $adding) { ProductEditor(product: $0, isNew: true) }
    }

    @ViewBuilder private var purchases: some View {
        let new = Starter.missingPurchases(store.state)
        if !new.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label("Tes nouveaux achats", systemImage: "bag.fill").display(.title3).foregroundStyle(Theme.accent)
                ForEach(new) { p in
                    HStack(spacing: 12) {
                        ProductImage(product: p, size: 40)
                        Text(p.name).font(.subheadline.weight(.medium))
                        Spacer()
                        Text(p.remaining.map { "\(Product.number($0)) \(p.form.unit($0))" } ?? "").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                Button { withAnimation(.snappy) { store.addPurchases(); purchasesDone = true } } label: {
                    Text("Ajouter les \(new.count) au stock").fontWeight(.bold).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).foregroundStyle(.black)
                Button("Non merci") { purchasesDone = true }.font(.subheadline).frame(maxWidth: .infinity)
            }
            .card(Theme.accent.opacity(0.5))
        }
    }

    @ViewBuilder private func section(_ title: String, _ products: [Product]) -> some View {
        if !products.isEmpty {
            Text(title).display(.title3).padding(.top, 8)
            ForEach(products) { p in
                Button { editing = p } label: {
                    HStack(spacing: 14) {
                        ProductImage(product: p)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).fontWeight(.semibold)
                            Text("\(p.brand) · \(p.form.title)").font(.subheadline).foregroundStyle(Theme.muted)
                            Text(status(p)).font(.caption).foregroundStyle(Theme.muted)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                    }
                    .card()
                }
                .buttonStyle(.plain)
                .opacity(p.discarded ? 0.5 : 1)
            }
        }
    }

    private func status(_ p: Product) -> String {
        let left = p.remaining.map { "Reste \(Product.number($0)) \(p.form.unit($0))" }
        let limit = p.limit.map { "Limite estimée \(Planner.text($0))" }
        let parts = [left, limit].compactMap { $0 }
        return parts.isEmpty ? "À compléter" : parts.joined(separator: " · ")
    }
}
