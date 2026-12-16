import PulseStackCore
import SwiftUI

struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step + 1), total: 4).padding(20)
            switch step {
            case 0: welcome
            case 1: page("Parle-moi de toi", "Pour adapter les conseils et écarter ce qui ne te convient pas.") { ProfileSections() }
            case 2: page("Quel sport, quel jour, à quelle heure ?", "Ton planning est calé dessus. Touche une séance pour la modifier.") { SessionsSection() }
            default: reminders
            }
            Button { next() } label: { Text(step == 3 ? "C'est parti" : "Continuer").fontWeight(.bold).frame(maxWidth: .infinity).padding(.vertical, 10) }
                .buttonStyle(.borderedProminent).foregroundStyle(.black).padding(20)
        }
        .background(Theme.bg)
    }

    private func next() { if step < 3 { step += 1 } else { store.onboarded = true } }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "square.stack.3d.up.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
                Text("PULSE STACK").display(.largeTitle)
                Text("Photographie tes compléments. L'app te dit quoi prendre, quand, combien, et quel pot finir en premier.").font(.title3).foregroundStyle(Theme.muted)
                if store.state.products.isEmpty {
                    Button { store.loadStarter() } label: { Label("Charger la liste de départ", systemImage: "tray.and.arrow.down.fill").frame(maxWidth: .infinity).padding(.vertical, 8) }
                        .buttonStyle(.bordered)
                    Text("13 compléments et une semaine type, modifiables. Sinon, continue avec une liste vide.").font(.footnote).foregroundStyle(Theme.muted)
                    Text("Déjà utilisée sur un autre appareil ? Attends quelques instants : tes données arrivent d'iCloud.").font(.footnote).foregroundStyle(Theme.muted)
                } else {
                    Label("\(store.state.products.count) compléments chargés", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func page<C: View>(_ title: String, _ text: String, @ViewBuilder content: () -> C) -> some View {
        SwiftUI.Form {
            Section {
                Text(title).display(.title)
                Text(text).foregroundStyle(Theme.muted)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            content()
        }
        .pulseForm()
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "bell.badge.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
            Text("Veux-tu des rappels ?").display(.largeTitle)
            Text("Une notification à chaque moment de prise, avec les quantités.").font(.title3).foregroundStyle(Theme.muted)
            if store.reminders { Label("Rappels activés", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
            else { Button("Activer les rappels") { Task { store.reminders = await Reminders.requestPermission() } }.buttonStyle(.bordered) }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
