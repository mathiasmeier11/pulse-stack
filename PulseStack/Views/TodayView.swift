import PulseStackCore
import SwiftUI

struct TodayView: View {
    @Environment(AppStore.self) private var store
    @State private var asking = LaunchOptions.demo && UserDefaults.standard.bool(forKey: "ask")

    @State private var forgotten: Intake?
    /// Jour affiché, en jours depuis aujourd'hui : 0 = aujourd'hui, -1 = hier.
    @State private var offset = LaunchOptions.demo ? UserDefaults.standard.integer(forKey: "offset") : 0
    static let maxBack = Planner.historyDays
    /// Les jours à venir se consultent (compétition, repos) mais ne se cochent pas.
    static let maxForward = 7

    var body: some View {
        let day = store.today.adding(days: offset)
        let isToday = offset == 0
        let future = offset > 0
        let plan = store.plan(on: day)
        let taken = plan.filter(\.taken).count
        TimelineView(.everyMinute) { _ in
        let now = store.nowMinutes
        let late = isToday ? Set(Planner.late(plan, now: now).map(\.id)) : []
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                dayBar
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.date(), format: .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_CH")))
                            .foregroundStyle(Theme.muted)
                        Text(title(day)).display(.largeTitle)
                    }
                    Spacer()
                    if !plan.isEmpty { ring(taken, plan.count) }
                }
                if offset < 0 {
                    Label("Jour passé : tu peux encore cocher ou décocher. Le stock suit.", systemImage: "clock.arrow.circlepath")
                        .font(.footnote).foregroundStyle(Theme.muted)
                } else if future {
                    Label("Jour à venir : aperçu. Tu peux annoncer un repos ou une compétition.", systemImage: "calendar.badge.clock")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
                if !plan.isEmpty && !future { status(plan, late: late.count, past: !isToday) }
                sessions(day)
                if isToday {
                    if store.profile.lowDairy == nil { dairyCard }
                    if !store.questions.isEmpty { questionCard }
                    ForEach(store.alerts.filter { $0.kind <= .wontFinish }.prefix(2)) { AlertRow(alert: $0) }
                }
                if plan.isEmpty {
                    ContentUnavailableView("Rien à prendre", systemImage: "leaf.fill", description: Text("Ajoute tes compléments dans l'onglet Stock."))
                }
                ForEach(groups(plan), id: \.0) { _, intakes in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(intakes[0].moved ? "À rattraper" : intakes[0].slot.title).display(.title3)
                            Spacer()
                            let left = intakes.filter { !$0.taken }
                            if left.count > 1 && !future {
                                Button("Tout prendre") { withAnimation(.snappy) { store.take(left) } }.font(.subheadline.weight(.semibold)).buttonStyle(.bordered)
                            }
                            Text(clock(intakes[0].minutes)).foregroundStyle(Theme.muted).monospacedDigit()
                        }
                        ForEach(intakes) { i in
                            IntakeRow(intake: i, late: late.contains(i.id), readOnly: future,
                                      onForgot: isToday && !i.taken && i.minutes <= now && now < 24 * 60 ? { forgotten = i } : nil)
                        }
                    }
                }
                let dropped = store.dropped(on: day)
                if !dropped.isEmpty { droppedList(dropped, today: isToday) }
                if let range = store.profile.proteinRange {
                    Label("Objectif protéines : \(range.lowerBound) à \(range.upperBound) g par jour, aliments compris", systemImage: "fork.knife")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            .padding(20)
        }
        }
        .background(Theme.bg)
        // Glisser à gauche : jour suivant ; à droite : jour précédent.
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            let dx = v.translation.width
            guard abs(dx) > 80, abs(dx) > 2 * abs(v.translation.height) else { return }
            move(dx < 0 ? 1 : -1)
        })
        .onChange(of: store.today) { offset = 0 }
        .onChange(of: store.requestedDay) { openRequested() }
        .onAppear { openRequested() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                store.refreshDayIfNeeded()
            }
        }
        .sheet(isPresented: $asking) { QuestionsView() }
        .sheet(item: $forgotten) { CatchUpView(intake: $0) }
    }

    private func move(_ step: Int) {
        let new = min(Self.maxForward, max(-Self.maxBack, offset + step))
        if new != offset { withAnimation(.snappy) { offset = new } }
    }

    /// Jour touché dans l'onglet Semaine.
    private func openRequested() {
        guard let d = store.requestedDay else { return }
        offset = min(Self.maxForward, max(-Self.maxBack, store.today.days(until: d)))
        store.requestedDay = nil
    }

    private var dairyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Une question", systemImage: "questionmark.bubble.fill").fontWeight(.bold).foregroundStyle(Theme.accent)
            Text("Tu manges peu de produits laitiers (lait, yaourt, fromage) ?").fontWeight(.semibold)
            Text("Si oui, ton calcium + magnésium + D passe dans le planning, à la place du citrate de magnésium.")
                .font(.subheadline).foregroundStyle(Theme.muted)
            HStack {
                Button("Oui, peu") { withAnimation(.snappy) { store.setLowDairy(true) } }.buttonStyle(.borderedProminent).foregroundStyle(.black)
                Button("Non, normalement") { withAnimation(.snappy) { store.setLowDairy(false) } }.buttonStyle(.bordered)
            }
            .font(.subheadline.weight(.semibold))
        }
        .card(Theme.accent.opacity(0.4))
    }

    /// Flèches pour revenir sur les jours passés.
    private var dayBar: some View {
        HStack {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 30, height: 30)
            }
            .disabled(offset <= -Self.maxBack)
            .accessibilityLabel("Jour précédent")
            Spacer()
            if offset != 0 {
                Button("Aujourd'hui") { withAnimation(.snappy) { offset = 0 } }.font(.subheadline.weight(.semibold))
            }
            Spacer()
            Button { move(1) } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 30, height: 30)
            }
            .disabled(offset >= Self.maxForward)
            .accessibilityLabel("Jour suivant")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(Theme.accent)
    }

    private func title(_ day: Day) -> String {
        switch offset {
        case 0: return "AUJOURD'HUI"
        case -1: return "HIER"
        case 1: return "DEMAIN"
        default: return day.date().formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "fr_CH"))).uppercased()
        }
    }

    /// Une phrase qui dit où tu en es.
    private func status(_ plan: [Intake], late: Int, past: Bool) -> some View {
        let left = plan.filter { !$0.taken }
        return HStack(spacing: 10) {
            if left.isEmpty {
                Label(past ? "Tout était pris." : "Tout est pris. Bien joué.", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.accent)
            } else if past {
                Label("\(left.count) non pris", systemImage: "exclamationmark.circle.fill").foregroundStyle(Theme.orange)
            } else if late > 0 {
                Label("\(late) en retard", systemImage: "exclamationmark.circle.fill").foregroundStyle(Theme.orange)
            } else if let next = left.first {
                Label("Prochaine prise à \(clock(next.minutes))", systemImage: "clock.fill").foregroundStyle(Theme.accent)
            }
            Spacer()
            if store.streak > 1 { Label("\(store.streak) jours", systemImage: "flame.fill").foregroundStyle(Theme.yellow) }
        }
        .fontWeight(.semibold)
        .font(.subheadline)
    }

    private func groups(_ plan: [Intake]) -> [(String, [Intake])] {
        Dictionary(grouping: plan) { "\($0.minutes + 10000)-\($0.moved ? "m" : String($0.slot.rawValue))" }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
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

    @ViewBuilder private func sessions(_ day: Day) -> some View {
        let settings = store.state.settings
        let scheduled = settings.scheduled(on: day)
        if !scheduled.isEmpty {
            let isToday = day == store.today
            let rest = settings.isRest(on: day)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(scheduled) { s in
                    let skipped = settings.isSkipped(s, on: day)
                    HStack(spacing: 12) {
                        Image(systemName: s.focus.icon).foregroundStyle(skipped ? Theme.muted : Theme.accent).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(s.name).fontWeight(.semibold).strikethrough(skipped)
                            Text("\(clock(s.start)) · \(s.duration) min · \(s.focus.title)").font(.subheadline).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        if !skipped && s.focus != .flexibility {
                            let competition = settings.isCompetition(s, on: day)
                            Button {
                                withAnimation(.snappy) { store.update { $0.settings.setCompetition(!competition, s, on: day) } }
                            } label: { Image(systemName: competition ? "trophy.fill" : "trophy") }
                            .buttonStyle(.bordered).tint(competition ? Theme.yellow : Theme.muted)
                            .accessibilityLabel(competition ? "Compétition, retirer" : "Marquer comme compétition")
                        }
                        if scheduled.count > 1 {
                            Button(skipped ? "Rétablir" : "Annuler") {
                                withAnimation(.snappy) { store.update { $0.settings.setSkipped(!skipped, s, on: day) } }
                            }
                            .font(.subheadline).buttonStyle(.bordered)
                        }
                    }
                }
                if scheduled.contains(where: { settings.isCompetition($0, on: day) && !settings.isSkipped($0, on: day) }) {
                    Label("Compétition : électrolytes ajoutés pendant l'effort, si tu en as en stock.", systemImage: "trophy.fill")
                        .font(.footnote).foregroundStyle(Theme.yellow)
                }
                Divider()
                Toggle(isOn: Binding(get: { rest }, set: { on in withAnimation(.snappy) { store.setRest(on, on: day) } })) {
                    Label(isToday ? "Je ne m'entraîne pas aujourd'hui" : "Pas d'entraînement ce jour-là", systemImage: "bed.double.fill").font(.subheadline.weight(.semibold))
                }
                if rest {
                    let removed = Planner.removedByRest(store.state, store.profile, on: day)
                    Text(removed.isEmpty ? "Planning adapté au repos." : "Planning adapté. Retiré \(isToday ? "aujourd'hui" : "ce jour-là") : \(removed.map(\.title).joined(separator: ", ")).")
                        .font(.footnote).foregroundStyle(Theme.muted)
                    Text("Ce qui reste se prend aussi un jour de repos. Malade, avec vomissements ou diarrhée ? Mets la créatine en pause par prudence et bois suffisamment.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            .card(rest ? Theme.blue.opacity(0.5) : Theme.line)
        }
    }

    private func droppedList(_ dropped: [Intake], today: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(today ? "Sauté aujourd'hui" : "Sauté ce jour-là").display(.title3)
            ForEach(dropped) { i in
                HStack(spacing: 12) {
                    ProductImage(product: i.product, size: 34).opacity(0.5)
                    Text(i.product.name).foregroundStyle(Theme.muted)
                    Spacer()
                    Button("Rétablir") { withAnimation(.snappy) { store.restore(i) } }.font(.subheadline).buttonStyle(.bordered)
                }
            }
        }
        .card()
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

/// Maintiens la carte : elle se remplit de vert, puis la prise est validée. Le rond à droite fait pareil d'un simple toucher.
struct IntakeRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var intake: Intake
    var late = false
    /// Jour à venir : affiché, pas cochable.
    var readOnly = false
    /// Présent dès que l'heure prévue est passée.
    var onForgot: (() -> Void)?
    @State private var pressing = false
    @State private var pop = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            main
            if let onForgot {
                Button { onForgot() } label: { Label("J'ai oublié", systemImage: "arrow.uturn.forward.circle.fill").font(.subheadline.weight(.semibold)) }
                    .buttonStyle(.bordered).tint(Theme.orange)
            }
        }
        .padding(16)
        .background {
            GeometryReader { g in
                Theme.card
                Theme.accent.opacity(0.28)
                    .frame(width: intake.taken || pressing ? g.size.width : 0)
                    .animation(pressing ? .linear(duration: 0.45) : .snappy, value: pressing)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(intake.taken ? Theme.accent : late ? Theme.orange.opacity(0.6) : Theme.line))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onLongPressGesture(minimumDuration: 0.45) { if !intake.taken && !readOnly { confirm() } } onPressingChanged: { pressing = $0 && !intake.taken && !readOnly }
        .sensoryFeedback(.success, trigger: intake.taken) { _, now in now }
    }

    private var main: some View {
        let p = intake.product
        return HStack(spacing: 14) {
            ProductImage(product: p, size: 60).scaleEffect(pop ? 1.15 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).fontWeight(.semibold).strikethrough(intake.taken)
                Text(intake.doseText).display(.title3).foregroundStyle(Theme.accent)
                HStack(spacing: 4) {
                    Text(p.brand)
                    if late { Text("· en retard").foregroundStyle(Theme.orange) }
                    if p.ingredient.optional { Text("· facultatif") }
                    if p.needsCheck(on: intake.day) { Text("· à contrôler").foregroundStyle(Theme.orange) }
                }
                .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            if !readOnly {
            Button { confirm() } label: {
                Image(systemName: intake.taken ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 32)).foregroundStyle(intake.taken ? Theme.accent : Theme.muted)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(p.name), \(intake.doseText)").accessibilityValue(intake.taken ? "Pris" : "À prendre")
            }
        }
    }

    private func confirm() {
        let taking = !intake.taken
        withAnimation(.snappy) { store.toggle(intake) }
        guard taking, !reduceMotion else { return }
        withAnimation(.spring(duration: 0.2)) { pop = true }
        withAnimation(.spring(duration: 0.35, bounce: 0.5).delay(0.2)) { pop = false }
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
