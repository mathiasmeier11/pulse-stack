import CloudKit
import CoreData
import PulseStackCore
import SwiftData
import SwiftUI

/// Un enregistrement par produit, par prise et pour les réglages : iCloud fusionne donc élément par élément.
/// CloudKit exige des valeurs par défaut et interdit les contraintes d'unicité : les doublons sont traités au chargement.
@Model
final class Item {
    var key: String = ""
    var kind: String = ""
    var payload: Data = Data()
    var updatedAt: Date = Date.distantPast
    @Attribute(.externalStorage) var photo: Data?

    init(key: String, kind: String) { self.key = key; self.kind = kind }
}

@MainActor
@Observable
final class AppStore {
    static let shared = AppStore()
    private(set) var state = AppState()
    /// Santé : uniquement sur cet appareil, jamais dans iCloud.
    var profile = Profile() { didSet { if profile != oldValue { saveProfile(); reschedule() } } }
    var onboarded: Bool { didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") } }
    var reminders: Bool { didSet { UserDefaults.standard.set(reminders, forKey: "reminders"); reschedule() } }
    private(set) var today = Day(Date())
    /// Onglet affiché, et jour à ouvrir dans Aujourd'hui depuis Semaine.
    var tab = LaunchOptions.tab
    var requestedDay: Day?
    private(set) var cloudStatus = "Vérification…"
    private(set) var saveError: String?

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private var context: ModelContext
    @ObservationIgnored private var items: [String: Item] = [:]
    @ObservationIgnored private var images: [UUID: UIImage] = [:]
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var reminderTask: Task<Void, Never>?
    @ObservationIgnored private let cloud: Bool
    static let cloudID = "iCloud.ch.mathiasmeier.pulsestack"

    init() {
        let test = LaunchOptions.demo || LaunchOptions.fresh
        var usesCloud = !test
        let schema = Schema([Item.self])
        // groupContainer .none : sans lui, le groupe d'apps ferait chercher la base ailleurs et les données sembleraient perdues.
        var made: ModelContainer?
        if test {
            made = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none))
        } else {
            made = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .private(Self.cloudID)))
            if made == nil { // iCloud indisponible : l'app reste utilisable en local
                usesCloud = false
                made = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .none))
            }
        }
        guard let made else { fatalError("Impossible d'ouvrir la base de données") }
        container = made
        context = ModelContext(made)
        cloud = usesCloud
        onboarded = test ? LaunchOptions.demo : UserDefaults.standard.bool(forKey: "onboarded")
        reminders = test ? false : UserDefaults.standard.bool(forKey: "reminders")
        if !test, let data = try? Data(contentsOf: Self.profileURL), let p = try? JSONDecoder().decode(Profile.self, from: data) { profile = p }
        reload()
        today = currentDay()
        if LaunchOptions.demo { loadStarter(); profile.weight = 70; profile.diet = .noFish }
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleReload() }
        }
        Task { await refreshCloudStatus() }
    }

    // MARK: Lecture

    var plan: [Intake] { Planner.plan(state, profile, on: today) }
    var alerts: [StockAlert] { Planner.alerts(state, profile, today: today) }
    var suggestions: [Suggestion] { Planner.suggestions(state, profile, today: today) }
    var questions: [Question] { Planner.questions(state) }
    func plan(on day: Day) -> [Intake] { Planner.plan(state, profile, on: day) }
    func product(_ id: UUID) -> Product? { state.products.first { $0.id == id } }

    private func currentDay() -> Day { Day.current(startHour: state.settings.dayStartHour) }

    /// Minutes depuis minuit du jour affiché : après minuit, avant le début de la nouvelle journée, on dépasse 24 h.
    var nowMinutes: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let m = c.hour! * 60 + c.minute!
        return Day(Date()) == today ? m : m + 24 * 60
    }

    /// Appelé chaque minute : change de jour à l'heure réglée, même app ouverte.
    func refreshDayIfNeeded() { if currentDay() != today { refresh() } }

    func plannedByDefault(_ i: Ingredient) -> Bool { i.plannedByDefault || (i == .calcium && profile.lowDairy == true) }

    func refresh() {
        today = currentDay()
        reload()
        importTicks()
        reschedule()
        Task { await refreshCloudStatus() }
    }

    /// Prises cochées dans l'autre app. Le planning est partagé à nouveau avant d'oublier les coches.
    private func importTicks() {
        let ticks = Sharing.ticks()
        guard !ticks.isEmpty else { return }
        update { Planner.apply(ticks, to: &$0, profile) }
        guard saveError == nil else { return }
        Sharing.share(state, profile, today: today)
        Sharing.clear(ticks)
    }

    /// Les écritures iCloud arrivent par rafales : on regroupe les rechargements.
    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { self?.reload(); self?.reschedule() }
        }
    }

    private func reload() {
        context = ModelContext(container)
        guard let all = try? context.fetch(FetchDescriptor<Item>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])) else { return }
        items = [:]
        images = [:]
        var new = AppState()
        var duplicates = false
        let decoder = JSONDecoder()
        for item in all {
            if let kept = items[item.key] { // le plus récent est déjà retenu
                if kept.photo == nil, let photo = item.photo { kept.photo = photo }
                context.delete(item); duplicates = true; continue
            }
            items[item.key] = item
            switch item.kind {
            case "product": if let p = try? decoder.decode(Product.self, from: item.payload) { new.products.append(p) }
            case "log": if let l = try? decoder.decode(Log.self, from: item.payload) { new.logs.append(l) }
            case "adjustment": if let a = try? decoder.decode(Adjustment.self, from: item.payload) { new.adjustments.append(a) }
            case "settings": if let s = try? decoder.decode(Settings.self, from: item.payload) { new.settings = s }
            default: break
            }
        }
        new.products.sort { ($0.ingredient.title, $0.brand, $0.name) < ($1.ingredient.title, $1.brand, $1.name) }
        if duplicates { save() }
        state = new
    }

    // MARK: Écriture

    func update(_ change: (inout AppState) -> Void) {
        var new = state
        change(&new)
        new.adjustments.removeAll { $0.day < today.adding(days: -Planner.keepAdjustmentDays) }
        // Un pot qui entre dans le planning n'apparaît pas, non coché, sur les jours d'avant.
        let before = Dictionary(state.products.map { ($0.id, $0.inPlan) }, uniquingKeysWith: { a, _ in a })
        for i in new.products.indices where new.products[i].inPlan && before[new.products[i].id] != true && !state.products.isEmpty {
            new.products[i].planSince = today
        }
        let old = state
        let encoder = JSONEncoder()
        func put<T: Codable & Equatable>(_ key: String, _ kind: String, _ value: T, _ previous: T?) {
            if value == previous && items[key] != nil { return }
            guard let data = try? encoder.encode(value) else { return }
            let item = items[key] ?? Item(key: key, kind: kind)
            if items[key] == nil { context.insert(item); items[key] = item }
            item.payload = data
            item.updatedAt = Date()
        }
        func drop(_ key: String) {
            if let item = items.removeValue(forKey: key) { context.delete(item) }
        }
        let oldProducts = Dictionary(old.products.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for p in new.products { put(Self.key(p.id), "product", p, oldProducts[p.id]) }
        for id in Set(oldProducts.keys).subtracting(new.products.map(\.id)) { drop(Self.key(id)); images[id] = nil }

        let oldLogs = Dictionary(old.logs.map { (Self.key($0), $0) }, uniquingKeysWith: { a, _ in a })
        let newLogs = Dictionary(new.logs.map { (Self.key($0), $0) }, uniquingKeysWith: { a, _ in a })
        for (key, log) in newLogs { put(key, "log", log, oldLogs[key]) }
        for key in Set(oldLogs.keys).subtracting(newLogs.keys) { drop(key) }

        let oldChanges = Dictionary(old.adjustments.map { ("adjust-" + $0.key, $0) }, uniquingKeysWith: { _, b in b })
        let newChanges = Dictionary(new.adjustments.map { ("adjust-" + $0.key, $0) }, uniquingKeysWith: { _, b in b })
        for (key, a) in newChanges { put(key, "adjustment", a, oldChanges[key]) }
        for key in Set(oldChanges.keys).subtracting(newChanges.keys) { drop(key) }

        if new.settings != old.settings { put("settings", "settings", new.settings, old.settings) }
        save()
        state = new
        if currentDay() != today { today = currentDay() } // heure de début de journée modifiée
        reschedule()
    }

    /// Peu de produits laitiers : le calcium entre dans le planning et passe avant le citrate de magnésium.
    func setLowDairy(_ low: Bool) {
        profile.lowDairy = low
        update { s in for i in s.products.indices where s.products[i].ingredient == .calcium && !s.products[i].discarded { s.products[i].inPlan = low } }
    }

    private static func key(_ id: UUID) -> String { "product-\(id.uuidString)" }
    private static func key(_ l: Log) -> String { "log-\(l.day.key)-\(l.slot.rawValue)-\(l.productID.uuidString)" }

    private func save() {
        do { try context.save(); saveError = nil } catch { saveError = error.localizedDescription }
    }

    func toggle(_ intake: Intake) { update { Planner.toggle(&$0, intake) } }

    /// Déplace une prise oubliée ; nil = la sauter.
    func adjust(_ intake: Intake, to minutes: Int?) { update { Planner.adjust(&$0, intake, to: minutes) } }
    func restore(_ intake: Intake) { update { Planner.restore(&$0, intake) } }
    var dropped: [Intake] { dropped(on: today) }
    func dropped(on day: Day) -> [Intake] { Planner.dropped(state, profile, on: day) }

    func setRest(_ on: Bool, on day: Day) { update { $0.settings.setRest(on, on: day) } }

    func take(_ intakes: [Intake]) {
        update { s in for i in intakes where !i.taken { Planner.toggle(&s, i) } }
    }

    func takeAll(on day: Day, minutes: Int) { take(plan(on: day).filter { $0.minutes == minutes }) }

    var streak: Int { Planner.streak(state, today: today) }

    func put(_ product: Product) {
        update { s in
            if let i = s.products.firstIndex(where: { $0.id == product.id }) { s.products[i] = product } else { s.products.append(product) }
        }
    }

    func edit(_ id: UUID, _ change: (inout Product) -> Void) {
        guard var p = product(id) else { return }
        change(&p)
        put(p)
    }

    func delete(_ id: UUID) {
        update { s in
            s.products.removeAll { $0.id == id }
            s.logs.removeAll { $0.productID == id }
        }
    }

    func loadStarter() {
        update { s in
            let ids = Set(s.products.map(\.id))
            s.products += Starter.products.filter { !ids.contains($0.id) }
            if s.settings.sessions.isEmpty { s.settings.sessions = Starter.sessions }
        }
    }

    func addPurchases() { update { $0.products += Starter.missingPurchases($0) } }

    // MARK: Photos

    func image(for p: Product) -> UIImage? {
        if let image = images[p.id] { return image }
        var image = items[Self.key(p.id)]?.photo.flatMap(UIImage.init(data:))
        if image == nil, let name = p.photo { image = UIImage(named: name + ".jpg") }
        images[p.id] = image
        return image
    }

    func setPhoto(_ image: UIImage, for id: UUID) {
        guard let item = items[Self.key(id)], let data = image.resized(maxSide: 900).jpegData(compressionQuality: 0.7) else { return }
        item.photo = data
        item.updatedAt = Date()
        save()
        images[id] = UIImage(data: data)
        state = state // redessine les vues qui affichent la photo
    }

    // MARK: Profil, iCloud, rappels

    private static var profileURL: URL { URL.applicationSupportDirectory.appending(path: "profile.json") }

    private func saveProfile() {
        guard !LaunchOptions.demo, !LaunchOptions.fresh, let data = try? JSONEncoder().encode(profile) else { return }
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.profileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // Exclu aussi de la sauvegarde iCloud de l'iPhone.
        var url = Self.profileURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func refreshCloudStatus() async {
        guard cloud else { cloudStatus = "Désactivé : données sur cet appareil"; return }
        let status = try? await CKContainer(identifier: Self.cloudID).accountStatus()
        switch status {
        case .available: cloudStatus = "Activé"
        case .noAccount: cloudStatus = "Connecte-toi à iCloud dans Réglages"
        case .restricted: cloudStatus = "Bloqué sur cet appareil"
        default: cloudStatus = "Momentanément indisponible"
        }
    }

    private func reschedule() {
        reminderTask?.cancel()
        Sharing.share(state, profile, today: today)
        let (s, p, d, on) = (state, profile, today, reminders)
        reminderTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { await Reminders.schedule(s, p, from: d, enabled: on) }
        }
    }
}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
