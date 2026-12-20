import PulseStackCore
import SwiftUI

/// Ce que tu prends vraiment, complément par complément, sur les 30 derniers jours.
struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lines = Planner.history(store.state, store.profile, today: store.today)
        let taken = lines.map(\.taken).reduce(0, +), planned = lines.map(\.planned).reduce(0, +)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if lines.isEmpty {
                        ContentUnavailableView("Pas encore d'historique", systemImage: "chart.bar",
                                               description: Text("Coche tes prises : le bilan apparaît dès demain."))
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(percent(planned == 0 ? 1 : Double(taken) / Double(planned)))").display(.largeTitle).foregroundStyle(Theme.accent)
                            Text("\(taken) prises cochées sur \(planned)").foregroundStyle(Theme.muted)
                        }
                        Text("Le plus souvent oublié en premier").display(.title3)
                        ForEach(lines) { line in row(line) }
                        Text("Jours passés seulement, depuis le premier jour coché. Les jours de repos et les prises sautées ne comptent pas.")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("30 derniers jours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }

    private func row(_ line: HistoryLine) -> some View {
        let color = line.ratio >= 0.9 ? Theme.accent : line.ratio >= 0.6 ? Theme.yellow : Theme.orange
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(line.title).fontWeight(.semibold)
                Spacer()
                Text(percent(line.ratio)).fontWeight(.bold).foregroundStyle(color).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(color).frame(width: max(6, g.size.width * line.ratio))
                }
            }
            .frame(height: 8)
            Text("\(line.taken) sur \(line.planned)").font(.caption).foregroundStyle(Theme.muted)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func percent(_ r: Double) -> String { "\(Int((r * 100).rounded())) %" }
}
