import Foundation

struct CalendarDay: Identifiable, Equatable {
    let date: Date
    let dayNumber: Int
    let isInDisplayedMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let holiday: CalendarHoliday?

    var id: Date {
        date
    }
}
