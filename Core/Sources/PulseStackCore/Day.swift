import Foundation

/// Jour calendaire sans heure ni fuseau : évite les décalages d'un jour dans les dates de péremption.
public struct Day: Codable, Hashable, Comparable, Sendable {
    public var year: Int, month: Int, day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    /// Jour « vécu » : avant `startHour` (ex. 4 h), on est encore sur la journée de la veille.
    public static func current(_ date: Date = Date(), startHour: Int, calendar: Calendar = .current) -> Day {
        let today = Day(date, calendar: calendar)
        return calendar.component(.hour, from: date) < startHour ? today.adding(days: -1) : today
    }

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    var utcDate: Date { Self.utc.date(from: DateComponents(year: year, month: month, day: day))! }

    public static func lastOfMonth(_ year: Int, _ month: Int) -> Day {
        let first = Day(year, month, 1).utcDate
        return Day(year, month, utc.range(of: .day, in: .month, for: first)!.count)
    }

    public func adding(days: Int) -> Day {
        Day(Self.utc.date(byAdding: .day, value: days, to: utcDate)!, calendar: Self.utc)
    }

    /// Une date imprimée « 05/2026 » vaut fin de mois : on garde cette convention après l'ajout de la marge.
    public func adding(months: Int) -> Day {
        let isLast = self == Day.lastOfMonth(year, month)
        let d = Day(Self.utc.date(byAdding: .month, value: months, to: utcDate)!, calendar: Self.utc)
        return isLast ? .lastOfMonth(d.year, d.month) : d
    }

    public func days(until other: Day) -> Int {
        Self.utc.dateComponents([.day], from: utcDate, to: other.utcDate).day!
    }

    /// 1 = lundi … 7 = dimanche
    public var weekday: Int { (Self.utc.component(.weekday, from: utcDate) + 5) % 7 + 1 }
    public var monday: Day { adding(days: 1 - weekday) }
    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Date locale à une heure donnée, pour l'affichage et les rappels.
    public func date(minutes: Int = 12 * 60, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: minutes / 60, minute: minutes % 60))!
    }

    public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}
