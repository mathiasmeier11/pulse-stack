import XCTest
@testable import PulseStackCore

final class CoreTests: XCTestCase {
    let wed = Day(2026, 12, 16)
    let thu = Day(2026, 12, 17)
    let sun = Day(2026, 12, 20)
    let me = Profile()
    func state() -> AppState {
        var s = AppState(products: Starter.products)
        s.settings.sessions = Starter.sessions
        s.settings.sessions[0].duration = 80; s.settings.sessions[1].duration = 80; s.settings.sessions[2].duration = 80
        return s
    }
    func names(_ i: [Intake]) -> [String] { i.map { "\($0.slot.rawValue):\($0.product.brand) \($0.product.name)" } }
    func kinds(_ s: AppState, _ name: String, _ d: Day) -> [AlertKind] {
        let ids = s.products.filter { $0.name == name }.map(\.id)
        return Planner.alerts(s, me, today: d).filter { ids.contains($0.productID) }.map(\.kind)
    }

    func testDays() {
        XCTAssertEqual(wed.weekday, 3)
        XCTAssertEqual(wed.monday, Day(2026, 12, 14))
        XCTAssertEqual(Day.lastOfMonth(2028, 2), Day(2028, 2, 29))
        XCTAssertEqual(Day.lastOfMonth(2026, 11).adding(months: 2), Day(2027, 1, 31))
        XCTAssertEqual(Day(2026, 12, 30).adding(months: 2), Day(2027, 2, 28))
        XCTAssertEqual(Day(2026, 12, 31).days(until: Day(2027, 1, 2)), 2)
    }

    func testRestDayAndTrainingDay() {
        let daily = ["0:nu3 Créatine Creapure", "0:Sponser Sport Biotics"]
        let sport = daily + ["1:nu3 Collagène hydrolysé", "2:nu3 EAA tropical", "3:ESN Designer Whey vanille"]
        XCTAssertEqual(names(Planner.plan(state(), me, on: sun)), daily)
        XCTAssertEqual(names(Planner.plan(state(), me, on: wed)), sport, "mercredi : gymnastique")
        XCTAssertEqual(names(Planner.plan(state(), me, on: thu)), sport)
        XCTAssertEqual(Planner.plan(state(), me, on: thu).map(\.minutes), [450, 450, 1020, 1080, 1160])
    }

    func testFocusChangesPlan() {
        var s = state()
        s.settings.sessions = [Session(name: "Yoga", focus: .flexibility, days: [4], duration: 120)]
        XCTAssertFalse(Planner.plan(s, me, on: thu).contains { $0.product.ingredient.trainingOnly })
        s.settings.sessions = [Session(name: "Course", focus: .running, days: [4], start: 600, duration: 120)]
        let run = Planner.plan(s, me, on: thu)
        XCTAssertEqual(run.first { $0.product.ingredient == .maltodextrin }?.dose, 60)
        XCTAssertFalse(run.contains { $0.product.ingredient == .eaa })
    }

    func testSkippedSession() {
        var s = state()
        s.settings.setSkipped(true, s.settings.sessions[0], on: thu)
        XCTAssertFalse(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .whey })
        XCTAssertTrue(Planner.plan(s, me, on: thu.adding(days: 1)).contains { $0.product.ingredient == .whey })
    }

    func testCaffeineNeverInTheEvening() {
        var s = state()
        s.products = [Product(name: "Caf", ingredient: .caffeine, form: .capsule, dose: 1, inPlan: true)]
        XCTAssertTrue(Planner.plan(s, me, on: thu).isEmpty)
        s.settings.sessions[0].start = 10 * 60
        XCTAssertEqual(Planner.plan(s, me, on: thu).count, 1)
    }

    func testHealthProfileBlocks() {
        var p = Profile()
        XCTAssertNil(p.warning(for: .arginine))
        p.conditions = [.kidney]
        XCTAssertFalse(Planner.plan(state(), p, on: sun).contains { $0.product.ingredient == .creatine })
        XCTAssertTrue(Planner.alerts(state(), p, today: wed).contains { $0.kind == .medical })
        p.approved = [.creatine]
        XCTAssertTrue(Planner.plan(state(), p, on: sun).contains { $0.product.ingredient == .creatine })
        p = Profile(); p.allergies = "Protéines de LAIT"
        XCTAssertNotNil(p.warning(for: .whey)); XCTAssertNil(p.warning(for: .creatine))
        p.allergies = "produit de contraste"
        XCTAssertTrue(Ingredient.allCases.allSatisfy { p.warning(for: $0) == nil })
        p.weight = 70
        XCTAssertEqual(p.proteinRange, 112...154)
    }

    func testDinnerMovesAfterSession() {
        var s = state()
        s.products = [Product(name: "BA", ingredient: .betaAlanine, form: .powder)]
        s.settings.sessions[0].duration = 180
        XCTAssertEqual(Planner.plan(s, me, on: thu).map(\.minutes), [450, 1275])
        XCTAssertEqual(Planner.plan(s, me, on: sun).map(\.minutes), [450, 1170])
    }

    func testLateAndStreak() {
        var s = state()
        XCTAssertEqual(Planner.late(Planner.plan(s, me, on: thu), now: 509).count, 0)
        XCTAssertEqual(Planner.late(Planner.plan(s, me, on: thu), now: 510).count, 2)
        for d in [-2, -1] { let day = thu.adding(days: d); Planner.toggle(&s, Planner.plan(s, me, on: day)[0]) }
        XCTAssertEqual(Planner.streak(s, today: thu), 2)
        Planner.toggle(&s, Planner.plan(s, me, on: thu)[0])
        XCTAssertEqual(Planner.streak(s, today: thu), 3)
        XCTAssertEqual(Planner.streak(s, today: thu.adding(days: 2)), 0)
    }

    func testRestDayRemovesTrainingIntakes() {
        var s = state()
        XCTAssertFalse(s.settings.isRest(on: thu))
        s.settings.setRest(true, on: thu)
        XCTAssertTrue(s.settings.isRest(on: thu))
        XCTAssertEqual(Planner.plan(s, me, on: thu).map(\.product.ingredient), [.creatine, .probiotic])
        XCTAssertEqual(Planner.removedByRest(s, me, on: thu), [.collagen, .eaa, .whey])
        XCTAssertFalse(s.settings.isRest(on: thu.adding(days: 1)), "seul ce jour change")
        s.settings.setRest(false, on: thu)
        XCTAssertEqual(Planner.plan(s, me, on: thu).count, 5)
        XCTAssertFalse(s.settings.isRest(on: sun), "un jour sans séance n'est pas une annulation")
    }

    func testMoveAndDropForgottenIntake() {
        var s = state()
        let creatine = Planner.plan(s, me, on: thu)[0]
        Planner.adjust(&s, creatine, to: 750)
        var i = Planner.plan(s, me, on: thu).first { $0.product.ingredient == .creatine }!
        XCTAssertEqual(i.minutes, 750); XCTAssertTrue(i.moved)
        XCTAssertFalse(Planner.late(Planner.plan(s, me, on: thu), now: 600).contains { $0.product.ingredient == .creatine })
        XCTAssertEqual(Planner.plan(s, me, on: thu.adding(days: 1))[0].minutes, 450, "le lendemain ne bouge pas")
        s.settings.travelling = true // un autre pot de la même famille hérite du déplacement
        XCTAssertEqual(Planner.plan(s, me, on: thu).first { $0.product.ingredient == .creatine }?.minutes, 750)
        s.settings.travelling = false
        Planner.toggle(&s, i)
        i = Planner.plan(s, me, on: thu).first { $0.product.ingredient == .creatine }!
        XCTAssertTrue(i.taken); XCTAssertEqual(i.minutes, 750)
        Planner.toggle(&s, i)
        Planner.adjust(&s, i, to: nil)
        XCTAssertFalse(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .creatine })
        XCTAssertEqual(Planner.dropped(s, me, on: thu).map(\.product.ingredient), [.creatine])
        XCTAssertEqual(s.adjustments.count, 1)
        Planner.restore(&s, i)
        XCTAssertEqual(Planner.plan(s, me, on: thu).count, 5)
    }

    /// Cas réel : gym annulée, créatine oubliée le matin, il est 17 h.
    func testCancelledGymThenForgottenCreatine() {
        var s = state()
        s.settings.setRest(true, on: wed)
        let plan = Planner.plan(s, me, on: wed)
        XCTAssertEqual(plan.map(\.product.ingredient), [.creatine, .probiotic])
        let advice = Planner.catchUp(plan[0], s, now: 17 * 60)
        XCTAssertTrue(advice.worthIt)
        XCTAssertEqual(advice.minutes, s.settings.dinner)
        Planner.adjust(&s, plan[0], to: advice.minutes)
        XCTAssertEqual(Planner.plan(s, me, on: wed).map(\.product.ingredient), [.probiotic, .creatine])
    }

    func testCatchUpAdvice() {
        var s = state()
        func advice(_ ingredient: Ingredient, _ now: Int, slot: Slot? = nil) -> CatchUp {
            let p = Product(name: "x", ingredient: ingredient, form: .capsule)
            return Planner.catchUp(Intake(day: thu, slot: slot ?? ingredient.slots[0], minutes: 450, product: p, dose: nil, taken: false), s, now: now)
        }
        XCTAssertEqual(advice(.creatine, 600).minutes, 750)
        XCTAssertEqual(advice(.creatine, 800).minutes, 1170) // dîner
        XCTAssertEqual(advice(.creatine, 1400).minutes, 1400)
        XCTAssertTrue(advice(.betaAlanine, 840).worthIt)
        XCTAssertFalse(advice(.betaAlanine, 1100).worthIt)
        XCTAssertTrue(advice(.betaAlanine, 1300, slot: .dinner).worthIt)
        XCTAssertTrue(advice(.eaa, 1100).worthIt); XCTAssertFalse(advice(.eaa, 1200).worthIt)
        XCTAssertTrue(advice(.arginine, 1050).worthIt); XCTAssertFalse(advice(.arginine, 1090).worthIt)
        XCTAssertFalse(advice(.caffeine, 1050).worthIt)
        XCTAssertFalse(advice(.other, 600).worthIt)
        s.settings.setRest(true, on: thu)
        XCTAssertFalse(advice(.eaa, 1100).worthIt)
        for i in Ingredient.allCases { for now in stride(from: 0, to: 1440, by: 45) { XCTAssertGreaterThanOrEqual(advice(i, now).minutes, now) } }
    }

    func testDecemberPurchases() {
        var s = state()
        XCTAssertTrue(Starter.missingPurchases(AppState()).isEmpty)
        XCTAssertEqual(Starter.missingPurchases(s).count, 6)
        s.products += Starter.missingPurchases(s)
        XCTAssertTrue(Starter.missingPurchases(s).isEmpty)
        XCTAssertTrue(Planner.questions(AppState(products: Starter.purchases)).isEmpty, "tout est complet")
        func ingredients(_ d: Day, _ slot: Slot) -> Set<Ingredient> { Set(Planner.plan(s, me, on: d).filter { $0.slot == slot }.map(\.product.ingredient)) }
        XCTAssertEqual(ingredients(sun, .breakfast), [.creatine, .probiotic, .vitaminD, .omega3, .multivitamin])
        XCTAssertEqual(ingredients(sun, .dinner), [.magnesium])
        XCTAssertFalse(ingredients(thu, .during).contains(.electrolytes), "séance de 80 min")
        s.settings.sessions[0].duration = 120
        XCTAssertTrue(ingredients(thu, .during).contains(.electrolytes))
        let mg = Planner.plan(s, me, on: sun).first { $0.product.ingredient == .magnesium }!
        XCTAssertEqual(mg.doseText, "0,5 comprimé")
        // Même avec le calcium activé, un seul des deux par jour.
        let i = s.products.firstIndex { $0.ingredient == .calcium }!
        s.products[i].inPlan = true
        XCTAssertEqual(ingredients(sun, .dinner), [.magnesium])
        XCTAssertEqual(Planner.suggestions(s, me, today: wed).map(\.ingredient), [.betaAlanine])
        // 40 perles : fin le 27 janvier, rachat signalé deux semaines avant
        let d3 = s.products.first { $0.ingredient == .vitaminD }!
        XCTAssertEqual(Planner.finishDates(s, me, today: Day(2026, 12, 18))[d3.id], Day(2027, 1, 27))
    }

    func testConvivaLabels() {
        var g = LabelParser.parse(["conviva", "health & life", "Vitamin", "D3", "Vitamin D3 Perlen", "40 Perlen · perles"])
        XCTAssertEqual(g.ingredient, .vitaminD); XCTAssertEqual(g.form, .capsule); XCTAssertEqual(g.total, 40); XCTAssertEqual(g.brand, "Conviva")
        g = LabelParser.parse(["conviva", "Multi-", "vitamin", "Gummies", "Die Vitamine B6, B12, C und D", "60 Stück · pièces"])
        XCTAssertEqual(g.ingredient, .multivitamin); XCTAssertEqual(g.form, .gummy); XCTAssertEqual(g.total, 60)
        g = LabelParser.parse(["Calcium", "+Magnesium", "+Vitamin D", "15 Brausetabletten", "comprimés effervescents"])
        XCTAssertEqual(g.ingredient, .calcium); XCTAssertEqual(g.form, .tablet); XCTAssertEqual(g.total, 15)
        g = LabelParser.parse(["Magnesium", "Citrat", "14 Brausetabletten"])
        XCTAssertEqual(g.ingredient, .magnesium); XCTAssertEqual(g.total, 14)
        g = LabelParser.parse(["Electrolytes", "Mit Magnesiumcitrat", "20 Brausetabletten"])
        XCTAssertEqual(g.ingredient, .electrolytes); XCTAssertEqual(g.total, 20)
        g = LabelParser.parse(["Omega 3", "Fischöl", "30 Kapseln · gélules · capsule"])
        XCTAssertEqual(g.ingredient, .omega3); XCTAssertEqual(g.form, .capsule); XCTAssertEqual(g.total, 30)
        XCTAssertEqual(LabelParser.expiry(["260518-1", "05/2029"]), Day(2029, 5, 31))
        XCTAssertEqual(LabelParser.expiry(["09.2028", "L26251", "03:28"]), Day(2028, 9, 30))
        XCTAssertEqual(LabelParser.expiry(["L6197//2", "07.2029"]), Day(2029, 7, 31))
    }

    func testQuestions() {
        let q = Planner.questions(state())
        XCTAssertTrue(q.contains { $0.field == .expiry }); XCTAssertTrue(q.contains { $0.field == .dose })
        XCTAssertTrue(Planner.questions(AppState(products: [Product(name: "A", ingredient: .creatine, form: .powder, remaining: 5, expiry: wed)])).isEmpty)
    }

    func testOnlyOneCreatineAndCapsulesWhenTravelling() {
        var s = state()
        s.settings.travelling = true
        let c = Planner.plan(s, me, on: wed).filter { $0.product.ingredient == .creatine }
        XCTAssertEqual(c.map(\.product.brand), ["Inkospor"])
    }

    func testBCAAOnlyAfterEAA() {
        var s = state()
        let i = s.products.firstIndex { $0.ingredient == .eaa }!
        s.products[i].discarded = true
        let a = Planner.plan(s, me, on: thu).filter { $0.slot == .during }
        XCTAssertEqual(a.map(\.product.name), ["BCAA capsules"]) // limite la plus proche : 02.2027
    }

    func testWeekendChoice() {
        var s = state().settings
        let w = s.sessions[2], sat = Day(2026, 12, 19)
        XCTAssertEqual(s.sessions(on: sat).count, 1); XCTAssertEqual(s.sessions(on: sun).count, 0)
        s.choose(7, for: w, week: wed)
        XCTAssertEqual(s.sessions(on: sat).count, 0); XCTAssertEqual(s.sessions(on: sun).count, 1)
        XCTAssertEqual(s.sessions(on: Day(2026, 12, 26)).count, 1)
    }

    func testMaltodextrinOnlyForLongSessions() {
        var s = state()
        XCTAssertFalse(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .maltodextrin })
        s.settings.sessions[0].duration = 120
        XCTAssertTrue(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .maltodextrin })
        XCTAssertFalse(Planner.plan(s, me, on: sun).contains { $0.product.ingredient == .maltodextrin })
    }

    func testToggleUpdatesStockAndSurvivesEmptyPot() {
        var s = AppState(products: [Product(name: "A", ingredient: .creatine, form: .powder, remaining: 3),
                                    Product(name: "B", ingredient: .creatine, form: .powder, remaining: 100)])
        let a = Planner.plan(s, me, on: wed)[0]
        Planner.toggle(&s, a)
        XCTAssertEqual(s.products[0].remaining, 0)
        let after = Planner.plan(s, me, on: wed)
        XCTAssertEqual(after.count, 1, "pas de deuxième dose de créatine le même jour")
        XCTAssertTrue(after[0].taken)
        XCTAssertEqual(Planner.plan(s, me, on: thu).map(\.product.name), ["B"])
        Planner.toggle(&s, after[0])
        XCTAssertEqual(s.products[0].remaining, 3)
        XCTAssertTrue(s.logs.isEmpty)
    }

    func testLimits() {
        XCTAssertEqual(kinds(state(), "Sport Biotics", wed).prefix(2), [.check, .finishFirst])
        XCTAssertEqual(kinds(state(), "Sport Biotics", Day(2027, 2, 1)), [.discard])
        XCTAssertFalse(Planner.plan(state(), me, on: Day(2027, 2, 1)).contains { $0.product.ingredient == .probiotic })
        let strict = Product(name: "X", ingredient: .creatine, form: .powder, expiry: Day(2026, 12, 15), strictDate: true)
        XCTAssertFalse(strict.isUsable(on: wed))
        let oil = Product(name: "Huile", ingredient: .omega3, form: .capsule, expiry: Day(2026, 12, 15))
        XCTAssertFalse(oil.isUsable(on: wed))
    }

    func testCheckClearsWarning() {
        var p = Starter.products[0]
        XCTAssertTrue(p.needsCheck(on: wed))
        p.checkedOn = wed
        XCTAssertFalse(p.needsCheck(on: wed))
    }

    func withSessions(_ p: [Product]) -> AppState { var s = state(); s.products = p; return s }

    func testWontFinishAndRebuy() {
        // 100 g de collagène, 10 g × 6 séances par semaine = 12 jours
        var p = Product(name: "Col", ingredient: .collagen, form: .powder, remaining: 100, expiry: Day(2026, 12, 20), strictDate: true)
        XCTAssertEqual(kinds(withSessions([p]), "Col", wed), [.wontFinish])
        p.strictDate = false
        XCTAssertEqual(kinds(withSessions([p]), "Col", wed), [])

        var s = withSessions([Product(name: "A", ingredient: .creatine, form: .powder, remaining: 50, expiry: Day(2028, 1, 1))])
        XCTAssertEqual(Planner.finishDates(s, me, today: wed).values.first, Day(2026, 12, 26))
        XCTAssertEqual(kinds(s, "A", wed), [.rebuy])
        s.products.append(Product(name: "B", ingredient: .creatine, form: .powder, remaining: 300, expiry: Day(2028, 2, 1)))
        XCTAssertFalse(Planner.alerts(s, me, today: wed).contains { $0.kind == .rebuy }, "un autre pot suffit")
    }

    func testSuggestions() {
        var p = Profile(); p.diet = .noFish
        XCTAssertEqual(Planner.suggestions(state(), p, today: wed).map(\.ingredient), [.vitaminD, .omega3, .betaAlanine])
        p.diet = .omnivore; p.goals = [.health]
        XCTAssertEqual(Planner.suggestions(state(), p, today: Day(2027, 7, 1)).map(\.ingredient), [])
        p.diet = .vegan
        XCTAssertTrue(Planner.suggestions(state(), p, today: wed).contains { $0.ingredient == .vitaminB12 })
    }

    func testDoseText() {
        XCTAssertEqual(Product(name: "", ingredient: .betaAlanine, form: .powder).doseText, "1,6 g")
        XCTAssertEqual(Product(name: "", ingredient: .other, form: .capsule, dose: 1).doseText, "1 capsule")
        XCTAssertEqual(Product(name: "", ingredient: .creatine, form: .capsule).doseText, "Dose de l'étiquette")
    }

    func testExpiryFormats() {
        XCTAssertEqual(LabelParser.expiry(["MHD: 05/2026", "LOT: 66299"]), Day(2026, 5, 31))
        XCTAssertEqual(LabelParser.expiry(["09/2026 L 01", "21 06 32"]), Day(2026, 9, 30))
        XCTAssertEqual(LabelParser.expiry(["L250327", "11.2026"]), Day(2026, 11, 30))
        XCTAssertEqual(LabelParser.expiry(["23122532", "30.12.2026"]), Day(2026, 12, 30))
        XCTAssertNil(LabelParser.expiry(["3505-100-6", "23122532", "45.2026", "31.02.2026"]))
    }

    func testLabels() {
        var g = LabelParser.parse(["nu³", "Creatine", "Powder", "Creapure", "500 g"])
        XCTAssertEqual([g.ingredient], [.creatine]); XCTAssertEqual(g.form, .powder); XCTAssertEqual(g.total, 500); XCTAssertEqual(g.brand, "nu3")
        g = LabelParser.parse(["nu3", "L-Arginine Capsules", "2,2g per portion", "160 Capsules"])
        XCTAssertEqual(g.ingredient, .arginine); XCTAssertEqual(g.form, .capsule); XCTAssertEqual(g.total, 160)
        g = LabelParser.parse(["SPONSER", "Sport", "Biotics", "23 mia. Cultures"])
        XCTAssertEqual(g.ingredient, .probiotic); XCTAssertEqual(g.brand, "Sponser")
        g = LabelParser.parse(["ESN", "DESIGNER", "WHEY PROTEIN", "300g / 0.66 lb"])
        XCTAssertEqual(g.ingredient, .whey); XCTAssertEqual(g.form, .powder); XCTAssertEqual(g.total, 300)
        g = LabelParser.parse(["nu3", "EAA Powder", "4,6 g", "400 g"])
        XCTAssertEqual(g.ingredient, .eaa); XCTAssertEqual(g.total, 400)
    }

    /// Données écrites par la toute première version : elles doivent rester lisibles à chaque mise à jour.
    func testFirstVersionDataStillLoads() throws {
        let id = "5A7C0000-0000-4000-8000-000000000003"
        let product = #"{"id":"\#(id)","name":"Créatine","brand":"nu3","ingredient":"creatine","form":"powder","dose":5,"doseHint":"","remaining":320,"expiry":{"year":2026,"month":5,"day":31},"strictDate":false,"checkedOn":{"year":2026,"month":12,"day":16},"inPlan":true,"discarded":false,"photo":"seed-creatine-nu3"}"#
        let settings = #"{"sessions":[{"id":"\#(id)","name":"Gym","focus":"gymnastics","days":[3],"pickOne":false,"start":1080,"duration":120}],"choices":{},"skipped":[],"breakfast":450,"dinner":1170,"travelling":false}"#
        let log = #"{"day":{"year":2026,"month":12,"day":16},"slot":0,"productID":"\#(id)","amount":5}"#
        let d = JSONDecoder()
        let p = try d.decode(Product.self, from: Data(product.utf8))
        XCTAssertEqual(p.remaining, 320); XCTAssertEqual(p.expiry, Day(2026, 5, 31)); XCTAssertEqual(p.checkedOn, wed)
        XCTAssertEqual(try d.decode(Settings.self, from: Data(settings.utf8)).sessions.first?.duration, 120)
        XCTAssertEqual(try d.decode(Log.self, from: Data(log.utf8)).amount, 5)
    }

    func testStateRoundTrip() throws {
        var s = state()
        s.settings.choose(7, for: s.settings.sessions[2], week: wed)
        Planner.toggle(&s, Planner.plan(s, me, on: wed)[0])
        let back = try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.products, s.products); XCTAssertEqual(back.settings, s.settings); XCTAssertEqual(back.logs, s.logs)
    }

    func testDayStartsAt4() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        func at(_ h: Int, _ m: Int) -> Date { c.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: h, minute: m))! }
        XCTAssertEqual(Day.current(at(0, 26), startHour: 4, calendar: c), Day(2026, 12, 20))
        XCTAssertEqual(Day.current(at(4, 0), startHour: 4, calendar: c), Day(2026, 12, 21))
        XCTAssertEqual(Day.current(at(0, 26), startHour: 0, calendar: c), Day(2026, 12, 21))
        XCTAssertEqual(Settings().dayStartHour, 4)
    }

    func testCompetitionAddsElectrolytes() {
        var s = state()
        s.products += Starter.purchases
        XCTAssertFalse(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .electrolytes }, "80 min : pas d'électrolytes")
        s.settings.setCompetition(true, s.settings.sessions[0], on: thu)
        XCTAssertTrue(Planner.plan(s, me, on: thu).contains { $0.product.ingredient == .electrolytes && $0.slot == .during })
        XCTAssertFalse(Planner.plan(s, me, on: Day(2026, 12, 18)).contains { $0.product.ingredient == .electrolytes }, "seulement ce jour-là")
        s.settings.setCompetition(false, s.settings.sessions[0], on: thu)
        XCTAssertNil(s.settings.competitions)
    }

    func testLowDairyPutsCalciumFirst() {
        var s = state()
        s.products += Starter.purchases
        s.products[s.products.firstIndex { $0.ingredient == .calcium }!].inPlan = true
        func evening(_ p: Profile) -> [Ingredient] { Planner.plan(s, p, on: sun).filter { $0.slot == .dinner }.map(\.product.ingredient) }
        XCTAssertEqual(evening(me), [.magnesium])
        var low = me; low.lowDairy = true
        XCTAssertEqual(evening(low), [.calcium], "jamais les deux le même jour")
        s.products[s.products.firstIndex { $0.ingredient == .calcium }!].remaining = 0
        XCTAssertEqual(evening(low), [.magnesium], "le citrate prend le relais")
        s.products.removeAll { $0.ingredient == .calcium }
        XCTAssertTrue(Planner.suggestions(s, low, today: sun).contains { $0.ingredient == .calcium })
    }

    func testPlanSinceHidesEarlierDays() {
        var s = state()
        var d3 = Starter.purchases[0]; d3.planSince = thu
        s.products.append(d3)
        XCTAssertFalse(Planner.plan(s, me, on: wed).contains { $0.product.id == d3.id })
        XCTAssertTrue(Planner.plan(s, me, on: thu).contains { $0.product.id == d3.id })
    }

    func testHistory() {
        var s = state()
        XCTAssertTrue(Planner.history(s, me, today: sun).isEmpty, "rien coché : pas d'historique")
        // Créatine prise mercredi et jeudi, rien d'autre.
        for d in [wed, thu] { Planner.toggle(&s, Planner.plan(s, me, on: d).first { $0.product.ingredient == .creatine }!) }
        let h = Planner.history(s, me, today: Day(2026, 12, 18))
        let creatine = h.first { $0.title == "Créatine" }!
        XCTAssertEqual(creatine.taken, 2); XCTAssertEqual(creatine.planned, 2)
        XCTAssertEqual(h.first { $0.title == "Whey" }?.planned, 2)
        XCTAssertEqual(h.first?.ratio, 0, "le plus oublié en premier")
    }

    func testSharedPlanMatchesTheApp() throws {
        var s = state()
        s.products[2].remaining = 20 // créatine nu3, 5 g par jour
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let shared = Planner.shared(s, me, today: thu, app: "Pulse Stack", link: "pulsestack://", calendar: utc)
        let plan = Planner.plan(s, me, on: thu)
        XCTAssertEqual(shared.doses.prefix(plan.count).map(\.id), plan.map(\.id))
        let creatine = try XCTUnwrap(shared.doses.first { $0.product == "Créatine Creapure (nu3)" })
        XCTAssertEqual(creatine.amount, "5 g")
        XCTAssertEqual(creatine.moment, "Petit-déjeuner")
        XCTAssertEqual(creatine.date, thu.date(minutes: 450, calendar: utc))
        XCTAssertEqual(shared.validUntil, thu.adding(days: 14).date(minutes: 240, calendar: utc))
        XCTAssertEqual(shared.recaps.first, thu.date(minutes: 22 * 60, calendar: utc))
        XCTAssertEqual(shared.stock.first { $0.product == "Créatine Creapure (nu3)" }?.remaining, "20 g")
        XCTAssertNil(shared.stock.first { $0.product.contains("Whey") }?.remaining)
        // Tous les pots y sont, ceux hors planning compris, sauf les pots jetés ou vides.
        XCTAssertEqual(shared.stock.count, s.products.count)
        XCTAssertEqual(shared.stock.first { $0.product == "L-Arginine (nu3)" }?.planned, false)
        XCTAssertEqual(shared.stock.first { $0.product == "Créatine Creapure (nu3)" }?.planned, true)
        s.products[0].discarded = true; s.products[1].remaining = 0
        XCTAssertEqual(Planner.shared(s, me, today: thu, app: "", link: "").stock.count, s.products.count - 2)
        s.settings.eveningReminder = false
        XCTAssertEqual(Planner.shared(s, me, today: thu, app: "", link: "").recaps, [])
    }

    func testTicksFromTheOtherApp() throws {
        var s = state()
        s.products[2].remaining = 20
        let intake = try XCTUnwrap(Planner.plan(s, me, on: thu).first { $0.product.id == s.products[2].id })
        Planner.apply([intake.id: true, "n'importe quoi": true, "2026-12-17-0-\(UUID().uuidString)": true], to: &s, me)
        XCTAssertEqual(s.logs.count, 1)
        XCTAssertEqual(s.products[2].remaining, 15)
        Planner.apply([intake.id: true], to: &s, me) // déjà pris : le stock ne baisse pas deux fois
        XCTAssertEqual(s.products[2].remaining, 15)
        // Pot retiré du planning entre-temps : la coche compte quand même, et s'annule.
        s.products[2].inPlan = false
        Planner.apply([intake.id: false], to: &s, me)
        XCTAssertEqual(s.logs, [])
        XCTAssertEqual(s.products[2].remaining, 20)
        Planner.apply([intake.id: true], to: &s, me)
        XCTAssertEqual(s.products[2].remaining, 15)
    }
}
