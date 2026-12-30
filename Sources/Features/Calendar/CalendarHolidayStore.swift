import Foundation

enum CalendarHolidayKind: String, Equatable {
    case rest
    case work
}

struct CalendarHoliday: Equatable {
    let kind: CalendarHolidayKind
    let nameKey: String
    let name: String
    let title: String
}

struct CalendarHolidayStore {
    private struct Payload: Decodable {
        let years: [Year]
    }

    private struct Year: Decodable {
        let holidays: [Holiday]
    }

    private struct Holiday: Decodable {
        let nameKey: String
        let rest: [String]
        let work: [String]
    }

    private let holidaysByDate: [String: CalendarHoliday]

    init(bundle: Bundle = .main, locale: Locale = Locale(identifier: "zh-Hans")) {
        let localization = CalendarHolidayLocalization(bundle: bundle, locale: locale)
        guard
            let url = bundle.url(forResource: "ChinaHolidays", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else {
            holidaysByDate = [:]
            return
        }

        var index: [String: CalendarHoliday] = [:]
        var hasDuplicateDate = false
        for year in payload.years {
            for holiday in year.holidays {
                let name = localization.value(for: holiday.nameKey) ?? holiday.nameKey
                for date in holiday.rest {
                    hasDuplicateDate = hasDuplicateDate || index[date] != nil
                    index[date] = CalendarHoliday(
                        kind: .rest,
                        nameKey: holiday.nameKey,
                        name: name,
                        title: "\(name)\(localization.value(for: "holiday.rest") ?? "放假")"
                    )
                }
                for date in holiday.work {
                    hasDuplicateDate = hasDuplicateDate || index[date] != nil
                    index[date] = CalendarHoliday(
                        kind: .work,
                        nameKey: holiday.nameKey,
                        name: name,
                        title: "\(name)\(localization.value(for: "holiday.work") ?? "补班")"
                    )
                }
            }
        }
        holidaysByDate = hasDuplicateDate ? [:] : index
    }

    init(records: [String: CalendarHoliday]) {
        holidaysByDate = records
    }

    func holiday(on date: Date, calendar: Calendar) -> CalendarHoliday? {
        holidaysByDate[Self.key(for: date, calendar: calendar)]
    }

    var records: [String: CalendarHoliday] {
        holidaysByDate
    }

    private static func key(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year!, components.month!, components.day!)
    }
}

private struct CalendarHolidayLocalization {
    private let values: [String: [String: String]]
    private let languageColumn: String

    init(bundle: Bundle, locale: Locale) {
        languageColumn = Self.column(for: locale)
        guard
            let url = bundle.url(forResource: "CalendarHolidayLocalization", withExtension: "csv"),
            let contents = try? String(contentsOf: url, encoding: .utf8)
        else {
            values = [:]
            return
        }

        let rows = contents.split(whereSeparator: \.isNewline).map {
            $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        }
        guard let header = rows.first else {
            values = [:]
            return
        }

        var result: [String: [String: String]] = [:]
        for row in rows.dropFirst() where row.count == header.count {
            result[row[0]] = Dictionary(uniqueKeysWithValues: zip(header, row).map { ($0.0, $0.1) })
        }
        values = result
    }

    func value(for key: String) -> String? {
        values[key]?[languageColumn] ?? values[key]?["en"] ?? values[key]?["zh"]
    }

    private static func column(for locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier ?? "en"
        if language == "zh", locale.language.script?.identifier == "Hant" {
            return "zh-Hant"
        }
        return ["vi", "en", "es", "hi", "zh", "ja", "pt", "fr", "de", "it", "tr", "ko", "ar"].contains(language)
            ? language
            : "en"
    }
}
