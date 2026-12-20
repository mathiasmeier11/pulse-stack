import PulseStackCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                ProfileSections()
                SessionsSection()
                Section {
                    TimeField(title: "Petit-déjeuner", minutes: setting(\.breakfast))
                    TimeField(title: "Dîner", minutes: setting(\.dinner))
                    Toggle("En déplacement : capsules d'abord", isOn: setting(\.travelling))
                    Stepper("Nouvelle journée à \(store.state.settings.dayStartHour) h", value: Binding(
                        get: { store.state.settings.dayStartHour }, set: { h in store.update { $0.settings.dayStart = h } }), in: 0...6)
                } header: { Text("Journée") } footer: {
                    Text("Avant cette heure, l'app reste sur la journée de la veille : à 0 h 30, tu peux encore cocher ta prise du soir.")
                }
                Section {
                    Toggle("Me rappeler les prises", isOn: Binding(get: { store.reminders }, set: { on in
                        if !on { store.reminders = false } else { Task { store.reminders = await Reminders.requestPermission() } }
                    }))
                    if store.reminders {
                        Toggle("Rappel du soir s'il reste des prises", isOn: Binding(
                            get: { store.state.settings.eveningReminderOn }, set: { on in store.update { $0.settings.eveningReminder = on } }))
                    }
                } header: { Text("Rappels") } footer: { Text("Prévus 14 jours à l'avance : ouvre l'app au moins une fois par semaine. Le rappel du soir arrive vers 22 h, 30 min après ta dernière prise, seulement s'il reste quelque chose à cocher. S'ils ne s'activent pas, autorise les notifications dans Réglages.") }
                Section {
                    LabeledContent("Synchronisation", value: store.cloudStatus)
                    if let e = store.saveError { Text(e).foregroundStyle(Theme.red) }
                } header: { Text("iCloud") } footer: { Text("Synchronisés : produits, photos, entraînements et prises. Poids, allergies et santé restent sur cet appareil.") }
                Section {
                    Text("Pulse Stack organise tes prises. Ce n'est pas un dispositif médical et il ne remplace pas l'avis d'un médecin ou d'un pharmacien.").font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            .pulseForm()
            .navigationTitle("Réglages")
        }
    }

    private func setting<T>(_ path: WritableKeyPath<PulseStackCore.Settings, T>) -> Binding<T> {
        Binding(get: { store.state.settings[keyPath: path] }, set: { new in store.update { $0.settings[keyPath: path] = new } })
    }
}

struct SessionsSection: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Session?

    var body: some View {
        Section {
            ForEach(store.state.settings.sessions) { s in
                Button { editing = s } label: {
                    HStack(spacing: 12) {
                        Image(systemName: s.focus.icon).foregroundStyle(Theme.accent).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(s.name).foregroundStyle(.white)
                            Text(summary(s)).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            .onDelete { offsets in store.update { $0.settings.sessions.remove(atOffsets: offsets) } }
            Button { editing = Session(name: "", focus: .strength, days: []) } label: { Label("Ajouter un entraînement", systemImage: "plus.circle.fill") }
        } header: { Text("Entraînements") }
        .sheet(item: $editing) { SessionEditor(session: $0) }
    }

    private func summary(_ s: Session) -> String {
        let days = s.days.sorted().map { String(weekdayNames[$0 - 1].prefix(3)) }.joined(separator: s.pickOne ? " ou " : ", ")
        return "\(s.focus.title) · \(days) · \(clock(s.start)) · \(s.duration) min"
    }
}

struct SessionEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var session: Session

    var body: some View {
        NavigationStack {
            SwiftUI.Form {
                Section("Quel sport ?") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Sport.presets, id: \.name) { sport in
                                let on = session.name == sport.name
                                Button { session.name = sport.name; session.focus = sport.focus } label: {
                                    Label(sport.name, systemImage: sport.focus.icon).font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14).padding(.vertical, 10)
                                        .background(on ? Theme.accent : Theme.line, in: Capsule())
                                        .foregroundStyle(on ? .black : .white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    TextField("Ou écris le tien", text: $session.name)
                    Picker("Type d'effort", selection: $session.focus) {
                        ForEach(Focus.allCases, id: \.self) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                }
                Section {
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { d in
                            let on = session.days.contains(d)
                            Button { if on { session.days.remove(d) } else { session.days.insert(d) } } label: {
                                Text(weekdayNames[d - 1].prefix(1).uppercased()).fontWeight(.bold)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(on ? Theme.accent : Theme.line, in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(on ? .black : .white)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(weekdayNames[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    Toggle("Un seul de ces jours par semaine", isOn: $session.pickOne)
                } header: { Text("Jours") } footer: { Text("Exemple : samedi ou dimanche. Tu choisis chaque semaine dans l'onglet Semaine.") }
                Section {
                    TimeField(title: "Début", minutes: $session.start)
                    Stepper("Durée : \(session.duration) min", value: $session.duration, in: 15...300, step: 15)
                } header: { Text("Horaire") } footer: { Text("Dès 90 min, l'app ajoute des glucides pendant l'effort si tu as de la maltodextrine.") }
            }
            .pulseForm()
            .navigationTitle("Entraînement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") { save() }.disabled(session.days.isEmpty) }
            }
        }
    }

    private func save() {
        if session.name.trimmingCharacters(in: .whitespaces).isEmpty { session.name = session.focus.title }
        let new = session
        store.update { s in
            if let i = s.settings.sessions.firstIndex(where: { $0.id == new.id }) { s.settings.sessions[i] = new } else { s.settings.sessions.append(new) }
        }
        dismiss()
    }
}

struct ProfileSections: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Section {
            LabeledContent("Poids (kg)") {
                TextField("?", value: $store.profile.weight, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            LabeledContent("Taille (cm)") {
                TextField("?", value: $store.profile.height, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            Picker("Âge", selection: $store.profile.age) { ForEach(AgeBand.allCases, id: \.self) { Text($0.title).tag($0) } }
            Picker("Alimentation", selection: $store.profile.diet) { ForEach(Diet.allCases, id: \.self) { Text($0.title).tag($0) } }
            Toggle("Je mange peu de produits laitiers", isOn: Binding(get: { store.profile.lowDairy == true }, set: { store.setLowDairy($0) }))
        } header: { Text("Toi") } footer: { Text("Peu de produits laitiers : le calcium + magnésium + D passe dans le planning, avant le citrate de magnésium. Ces infos restent sur cet appareil.") }
        Section("Objectifs") {
            ForEach(Goal.allCases, id: \.self) { g in Toggle(g.title, isOn: member(g, \.goals)) }
            if store.profile.goals.contains(.skin) {
                Text("Pour la peau, la crème solaire et le sommeil ont de meilleures preuves que les compléments.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        Section {
            ForEach(Condition.allCases, id: \.self) { c in Toggle(c.title, isOn: member(c, \.conditions)) }
            TextField("Allergies (ex. lait, poisson)", text: $store.profile.allergies, axis: .vertical)
        } header: { Text("Santé") } footer: { Text("Les compléments à risque sortent du planning tant qu'un médecin ne les a pas validés. Les allergies reconnues sont limitées (lait, poisson, algues) : lis toujours l'étiquette.") }
    }

    private func member<T: Hashable>(_ value: T, _ path: WritableKeyPath<Profile, Set<T>>) -> Binding<Bool> {
        Binding(get: { store.profile[keyPath: path].contains(value) }, set: { on in
            if on { store.profile[keyPath: path].insert(value) } else { store.profile[keyPath: path].remove(value) }
        })
    }
}
