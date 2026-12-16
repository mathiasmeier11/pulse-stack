import PulseStackCore
import SwiftUI

struct WeekView: View {
    @Environment(AppStore.self) private var store
    @State private var offset = 0

    var body: some View {
        let monday = store.today.monday.adding(days: offset * 7)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("SEMAINE").display(.largeTitle)
                    Spacer()
                    Button { offset -= 1 } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Semaine précédente")
                    Button("Auj.") { offset = 0 }.disabled(offset == 0)
                    Button { offset += 1 } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Semaine suivante")
                }
                .buttonStyle(.bordered)
                ForEach(store.state.settings.sessions.filter { $0.pickOne && $0.days.count > 1 }) { s in picker(s, monday) }
                ForEach(0..<7, id: \.self) { day($0, monday.adding(days: $0)) }
            }
            .padding(20)
        }
        .background(Theme.bg)
    }

    private func picker(_ s: Session, _ monday: Day) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(s.name) : quel jour ?").fontWeight(.semibold)
            Picker(s.name, selection: Binding(
                get: { store.state.settings.chosenDay(s, week: monday) ?? 6 },
                set: { new in store.update { $0.settings.choose(new, for: s, week: monday) } }
            )) {
                ForEach(s.days.sorted(), id: \.self) { Text(weekdayNames[$0 - 1].capitalized).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .card(Theme.accent.opacity(0.4))
    }

    private func day(_ index: Int, _ day: Day) -> some View {
        let plan = store.plan(on: day)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(weekdayNames[index].uppercased()).display(.title3).foregroundStyle(day == store.today ? Theme.accent : .white)
                Text("\(day.day).\(day.month)").foregroundStyle(Theme.muted)
                Spacer()
                ForEach(store.state.settings.sessions(on: day)) { s in
                    Label(s.focus.title, systemImage: s.focus.icon).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            if plan.isEmpty { Text("Rien à prendre").font(.subheadline).foregroundStyle(Theme.muted) }
            ForEach(plan) { i in
                HStack(spacing: 10) {
                    Text(clock(i.minutes)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.muted).frame(width: 46, alignment: .leading)
                    ProductImage(product: i.product, size: 34)
                    Text(i.product.ingredient.title).font(.subheadline.weight(.medium))
                    Spacer(minLength: 4)
                    Text(i.doseText).font(.subheadline).foregroundStyle(i.taken ? Theme.muted : Theme.accent).multilineTextAlignment(.trailing)
                    if i.taken { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                }
            }
            if day >= store.today && !store.state.settings.scheduled(on: day).isEmpty {
                let rest = store.state.settings.isRest(on: day)
                Button { withAnimation(.snappy) { store.setRest(!rest, on: day) } } label: {
                    Label(rest ? "Finalement, je m'entraîne" : "Je ne m'entraîne pas", systemImage: rest ? "figure.run" : "bed.double.fill")
                }
                .font(.subheadline).buttonStyle(.bordered).tint(rest ? Theme.blue : Theme.muted)
            }
        }
        .card(day == store.today ? Theme.accent.opacity(0.5) : Theme.line)
    }
}
