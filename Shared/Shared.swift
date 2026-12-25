import SwiftUI
import TateKit

enum Shared {
    static let group = "group.com.hgsldswk.tatecalendar"

    static var folder: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    static func today() -> Day {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return Day(c.year!, c.month!, c.day!)
    }
}

extension Color {
    init(hex: String) {
        let v = UInt32(hex, radix: 16) ?? 0x2B4C9B
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Palette {
    static let blue = Color(hex: "2B4C9B")
    static let sun = Color(hex: "F6D365")
    static let paper = Color(hex: "F8F6EC")
    static let ink = Color(hex: "23314F")
    static let line = Color(hex: "E4DECB")
    static let sunday = Color(hex: "D0453C")
    static let saturday = Color(hex: "2F6BD6")
    static let soft = Color(hex: "8A7F66")
}

extension Tag {
    static let school = Tag(id: "school", name: String(localized: "学校"), color: "CFDFF7", symbol: "graduationcap.fill")
    static let lesson = Tag(id: "lesson", name: String(localized: "習い事"), color: "F9D6CD", symbol: "music.note")
    static let health = Tag(id: "health", name: String(localized: "病院"), color: "F6D365", symbol: "cross.case.fill")
    static let work = Tag(id: "work", name: String(localized: "仕事"), color: "C3E3C6", symbol: "briefcase.fill")
    static let imported = Tag(id: "cal", name: String(localized: "取り込み"), color: "E6E2D6", symbol: "calendar")
    static let builtin = [school, lesson, health, work, imported]
}

extension Book {
    var allTags: [Tag] { Tag.builtin + (tags ?? []) }

    func tag(_ id: String?) -> Tag { allTags.first { $0.id == id } ?? .school }
}

extension Day {
    var weekdayName: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        let symbols = Locale.current.language.languageCode?.identifier == "en" ? calendar.shortWeekdaySymbols : calendar.veryShortWeekdaySymbols
        return symbols[(weekday + 1) % 7]
    }

    init(_ date: Date) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    var date: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    static func color(weekday: Int, holiday: Bool) -> Color {
        if holiday || weekday == 6 { return Palette.sunday }
        return weekday == 5 ? Palette.saturday : Palette.ink
    }
}
