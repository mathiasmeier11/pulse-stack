import PulseStackCore
import SwiftUI

struct TodayView: View {
    @Environment(AppStore.self) private var store
    @State private var asking = LaunchOptions.demo && UserDefaults.standard.bool(forKey: "ask")

    var body: some View {
        let plan = store.plan
        let taken = plan.filter(\.taken).count
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.today.date(), format: .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_CH")))
                            .foregroundStyle(Theme.muted)
                        Text("AUJOURD'HUI").display(.largeTitle)
                    }
                    Spacer()
                    if !plan.isEmpty { ring(taken, plan.count) }
                }
                sessions
                if !store.questions.isEmpty { questionCard }
                ForEach(store.alerts.filter { $0.kind <= .wontFinish }.prefix(2)) { AlertRow(alert: $0) }
                if plan.isEmpty {
                    ContentUnavailableView("Rien à prendre", systemImage: "leaf.fill", description: Text("Ajoute tes compléments dans l'onglet Stock."))
                }
                ForEach(groups(plan), id: \.0) { _, intakes in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(intakes[0].slot.title).display(.title3)
                            Spacer()
                            Text(clock(intakes[0].minutes)).foregroundStyle(Theme.muted).monospacedDigit()
                        }
                        ForEach(intakes) { IntakeRow(intake: $0) }
                    }
                }
                if let range = store.profile.proteinRange {
                    Label("Objectif protéines : \(range.lowerBound) à \(range.upperBound) g par jour, aliments compris", systemImage: "fork.knife")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            .padding(20)
        }
        .background(Theme.bg)
        .sheet(isPresented: $asking) { QuestionsView() }
    }

    private func groups(_ plan: [Intake]) -> [(String, [Intake])] {
        Dictionary(grouping: plan) { "\($0.minutes + 10000)-\($0.slot.rawValue)" }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    private func ring(_ done: Int, _ total: Int) -> some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 7)
            Circle().trim(from: 0, to: Double(done) / Double(total))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
            Text("\(done)/\(total)").display(.headline)
        }
        .frame(width: 62, height: 62)
        .animation(.snappy, value: done)
        .accessibilityElement().accessibilityLabel("\(done) prises sur \(total)")
    }

    private var sessions: some View {
        ForEach(store.state.settings.scheduled(on: store.today)) { s in
            let skipped = store.state.settings.isSkipped(s, on: store.today)
            HStack(spacing: 12) {
                Image(systemName: s.focus.icon).foregroundStyle(skipped ? Theme.muted : Theme.accent).frame(width: 28)
                VStack(alignment: .leading) {
                    Text(s.name).fontWeight(.semibold).strikethrough(skipped)
                    Text("\(clock(s.start)) · \(s.duration) min · \(s.focus.title)").font(.subheadline).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button(skipped ? "Rétablir" : "Annuler") { store.update { $0.settings.setSkipped(!skipped, s, on: store.today) } }
                    .font(.subheadline).buttonStyle(.bordered)
            }
            .card()
        }
    }

    private var questionCard: some View {
        Button { asking = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "questionmark.bubble.fill").font(.title2)
                VStack(alignment: .leading) {
                    Text("J'ai des questions").fontWeight(.bold)
                    Text("\(store.questions.count) infos manquantes sur tes pots").font(.subheadline).opacity(0.75)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(.black)
            .padding(16)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

struct IntakeRow: View {
    @Environment(AppStore.self) private var store
    var intake: Intake

    var body: some View {
        let p = intake.product
        Button { store.toggle(intake) } label: {
            HStack(spacing: 14) {
                ProductImage(product: p, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).fontWeight(.semibold).strikethrough(intake.taken)
                    Text(intake.doseText).display(.title3).foregroundStyle(Theme.accent)
                    HStack(spacing: 6) {
                        Text(p.brand)
                        if p.ingredient.optional { Text("· facultatif") }
                        if p.needsCheck(on: intake.day) { Text("· à contrôler").foregroundStyle(Theme.orange) }
                    }
                    .font(.caption).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: intake.taken ? "checkmark.circle.fill" : "circle")
                    .font(.title).foregroundStyle(intake.taken ? Theme.accent : Theme.muted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .card(intake.taken ? Theme.accent.opacity(0.5) : Theme.line)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: intake.taken) { _, now in now }
        .accessibilityValue(intake.taken ? "Pris" : "À prendre")
    }
}

struct AlertRow: View {
    @Environment(AppStore.self) private var store
    var alert: StockAlert
    @State private var editing: Product?

    var body: some View {
        if let p = store.product(alert.productID) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: alert.kind.icon).foregroundStyle(alert.kind.color).font(.title3).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.title).fontWeight(.bold).foregroundStyle(alert.kind.color)
                        Text("\(p.brand) \(p.name)").fontWeight(.medium)
                        Text(alert.detail).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
                HStack {
                    switch alert.kind {
                    case .check:
                        Button("Aspect normal") { store.edit(p.id) { $0.checkedOn = store.today } }
                        Button("Je jette", role: .destructive) { store.edit(p.id) { $0.discarded = true } }
                    case .discard:
                        Button("C'est jeté", role: .destructive) { store.edit(p.id) { $0.discarded = true } }
                    case .medical:
                        Button("Mon médecin est d'accord") { store.profile.approved.insert(p.ingredient) }
                    default:
                        Button("Voir le pot") { editing = p }
                    }
                }
                .buttonStyle(.bordered).font(.subheadline)
            }
            .card(alert.kind.color.opacity(0.4))
            .sheet(item: $editing) { ProductEditor(product: $0, isNew: false) }
        }
    }
}
