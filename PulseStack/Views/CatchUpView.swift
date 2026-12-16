import PulseStackCore
import SwiftUI

/// « J'ai oublié » : dit si la prise a encore du sens, et quand.
struct CatchUpView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var intake: Intake
    @State private var choosing = false
    @State private var time = 0

    private static func now() -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return c.hour! * 60 + c.minute!
    }

    var body: some View {
        let now = Self.now()
        let advice = Planner.catchUp(intake, store.state, now: now)
        let soon = advice.minutes - now < 15
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ProductImage(product: intake.product, size: 110)
                    Text(intake.product.name).foregroundStyle(Theme.muted)
                    Text(advice.worthIt ? "Pas grave, tu peux te rattraper" : "Saute-la pour aujourd'hui").display(.title).multilineTextAlignment(.center)
                    Text(advice.reason).multilineTextAlignment(.center).foregroundStyle(Theme.muted)
                    if advice.worthIt {
                        if soon { action("Je la prends maintenant", "checkmark.circle.fill", true) { store.toggle(intake) } }
                        else {
                            action("Déplacer à \(clock(advice.minutes))", "clock.arrow.circlepath", true) { store.adjust(intake, to: advice.minutes) }
                            action("Je la prends maintenant", "checkmark.circle.fill", false) { store.toggle(intake) }
                        }
                        if choosing {
                            VStack(spacing: 12) {
                                TimeField(title: "Nouvelle heure", minutes: $time)
                                Button("Déplacer à \(clock(time))") { store.adjust(intake, to: time); dismiss() }.buttonStyle(.bordered).disabled(time <= Self.now())
                            }
                            .card()
                        } else {
                            Button("Choisir une autre heure") { time = min(now + 60, 23 * 60 + 45); choosing = true }
                        }
                        Button("Sauter cette prise", role: .destructive) { store.adjust(intake, to: nil); dismiss() }
                    } else {
                        action("Sauter cette prise", "forward.fill", true) { store.adjust(intake, to: nil) }
                    }
                    Button("En fait, je l'avais prise") { store.toggle(intake); dismiss() }
                    Label("Ne double jamais la dose suivante pour compenser.", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.yellow)
                }
                .padding(24)
            }
            .background(Theme.bg)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder private func action(_ title: String, _ icon: String, _ main: Bool, _ run: @escaping () -> Void) -> some View {
        let label = Label(title, systemImage: icon).fontWeight(.bold).frame(maxWidth: .infinity).padding(.vertical, 8)
        if main { Button { run(); dismiss() } label: { label }.buttonStyle(.borderedProminent).foregroundStyle(.black) }
        else { Button { run(); dismiss() } label: { label }.buttonStyle(.bordered) }
    }
}
