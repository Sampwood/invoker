import XCTest
@testable import Invoker

final class CalendarHolidayViewModelTests: XCTestCase {
    private lazy var holidayStore = CalendarHolidayStore(
        bundle: Bundle(for: CalendarHolidayViewModelTests.self),
        locale: Locale(identifier: "zh-Hans")
    )

    func testBundledHolidayDataHasExpectedAnnualCounts() {
        let records = holidayStore.records.values

        XCTAssertEqual(records.filter { $0.kind == .rest && $0.nameKey.hasPrefix("holiday.") }.filter { $0.nameKey != "holiday.rest" }.count, 62)
        XCTAssertEqual(records.filter { $0.kind == .work }.count, 11)
        XCTAssertEqual(records.filter { $0.kind == .rest && $0.nameKey == "holiday.newYear" }.count, 6)
    }

    func testBundledHolidayDataUsesChineseTooltipText() {
        let calendar = makeCalendar(timeZone: "Asia/Shanghai")

        XCTAssertEqual(holidayStore.holiday(on: date(2026, 1, 3, calendar: calendar), calendar: calendar)?.title, "元旦放假")
        XCTAssertEqual(holidayStore.holiday(on: date(2026, 1, 4, calendar: calendar), calendar: calendar)?.title, "元旦补班")
    }

    func testMonthGridMarksRestWorkAndOrdinaryWeekend() {
        let calendar = makeCalendar(timeZone: "Asia/Shanghai")
        let viewModel = CalendarViewModel(
            calendar: calendar,
            todayProvider: { date(2026, 1, 5, calendar: calendar) },
            displayedMonth: date(2026, 1, 1, calendar: calendar),
            holidayStore: holidayStore
        )

        let byDay = Dictionary(
            uniqueKeysWithValues: viewModel.monthGrid.weeks
                .flatMap { $0 }
                .map { (dateKey($0.date, calendar: calendar), $0) }
        )

        XCTAssertEqual(byDay["2026-01-01"]?.holiday?.kind, .rest)
        XCTAssertEqual(byDay["2026-01-03"]?.holiday?.kind, .rest)
        XCTAssertEqual(byDay["2026-01-04"]?.holiday?.kind, .work)
        XCTAssertNil(byDay["2026-01-05"]?.holiday)
        XCTAssertNil(byDay["2026-01-10"]?.holiday)
        XCTAssertNil(byDay["2026-01-11"]?.holiday)
    }

    func testSpringFestivalSpansJanuaryAndFebruaryIn2027() {
        let calendar = makeCalendar(timeZone: "Asia/Shanghai")
        let store = holidayStore

        XCTAssertEqual(store.holiday(on: date(2027, 1, 31, calendar: calendar), calendar: calendar)?.kind, .work)
        XCTAssertEqual(store.holiday(on: date(2027, 2, 5, calendar: calendar), calendar: calendar)?.kind, .rest)
        XCTAssertEqual(store.holiday(on: date(2027, 2, 13, calendar: calendar), calendar: calendar)?.kind, .rest)
        XCTAssertEqual(store.holiday(on: date(2027, 2, 14, calendar: calendar), calendar: calendar)?.kind, .work)
    }

    func testAdjacentMonthUsesCalendarTimeZoneForNewYearMarker() {
        for timeZone in ["Asia/Shanghai", "America/Los_Angeles"] {
            let calendar = makeCalendar(timeZone: timeZone)
            let viewModel = CalendarViewModel(
                calendar: calendar,
                todayProvider: { date(2026, 12, 24, calendar: calendar) },
                displayedMonth: date(2026, 12, 15, calendar: calendar),
                holidayStore: holidayStore
            )

            let januaryFirst = viewModel.monthGrid.weeks
                .flatMap { $0 }
                .first { calendar.dateComponents([.year, .month, .day], from: $0.date) == DateComponents(year: 2027, month: 1, day: 1) }

            XCTAssertEqual(januaryFirst?.holiday?.kind, .rest, "Failed for \(timeZone)")
        }
    }

    func testSelectionAndTodayKeepHolidayMarkers() {
        let calendar = makeCalendar(timeZone: "Asia/Shanghai")
        let viewModel = CalendarViewModel(
            calendar: calendar,
            todayProvider: { date(2027, 2, 13, calendar: calendar) },
            displayedMonth: date(2027, 2, 1, calendar: calendar),
            holidayStore: holidayStore
        )

        viewModel.select(date(2027, 2, 14, calendar: calendar))
        let selected = viewModel.monthGrid.weeks.flatMap { $0 }.first { $0.isSelected }
        XCTAssertEqual(selected?.holiday?.kind, .work)

        viewModel.goToToday()
        let today = viewModel.monthGrid.weeks.flatMap { $0 }.first { $0.isToday }
        XCTAssertEqual(today?.holiday?.kind, .rest)
    }

    func testUnlistedYearKeepsCalendarInteractiveWithoutHolidayMarker() {
        let calendar = makeCalendar(timeZone: "Asia/Shanghai")
        let viewModel = CalendarViewModel(
            calendar: calendar,
            todayProvider: { date(2028, 2, 1, calendar: calendar) },
            displayedMonth: date(2028, 2, 1, calendar: calendar),
            holidayStore: holidayStore
        )

        XCTAssertEqual(viewModel.monthGrid.weeks.count, 6)
        XCTAssertTrue(viewModel.monthGrid.weeks.flatMap { $0 }.allSatisfy { $0.holiday == nil })

        viewModel.select(date(2028, 2, 14, calendar: calendar))
        XCTAssertEqual(calendar.component(.day, from: viewModel.selectedDate), 14)
    }

    private func makeCalendar(timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func dateKey(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year!, components.month!, components.day!)
    }
}
