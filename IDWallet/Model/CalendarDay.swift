//
//  CalendarDay.swift
//  IDWallet
//

import Foundation

/// A day on the Gregorian calendar, such as a date the machine-readable lines give.
struct CalendarDay: Hashable {
    let year: Int
    let month: Int
    let day: Int

    /// Nil unless it is a day on the calendar.
    init?(year: Int, month: Int, day: Int) {
        guard DateComponents(calendar: Self.calendar, year: year, month: month, day: day).isValidDate else {
            return nil
        }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day as `locale` writes a date in numbers, with the year in full, in Gregorian years and
    /// with the digits 0–9 whatever the locale's calendar and digits: 08/08/1988 in the US,
    /// 08.08.1988 in Germany, 1988/08/08 in Japan.
    func text(in locale: Locale) -> String {
        var components = Locale.Components(locale: locale)
        components.calendar = .gregorian
        components.numberingSystem = Locale.NumberingSystem("latn")
        let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
        let style = Date.FormatStyle(locale: Locale(components: components), calendar: Self.calendar, timeZone: Self.calendar.timeZone)
            .day(.twoDigits)
            .month(.twoDigits)
            .year(.defaultDigits)
        return date.formatted(style)
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
