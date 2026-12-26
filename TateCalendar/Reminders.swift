import UserNotifications
import TateKit

enum Reminders {
    static var hour: Int { UserDefaults.standard.object(forKey: "remindHour") as? Int ?? 19 }

    static func ask() async -> Bool {
        if ProcessInfo.processInfo.arguments.contains("-demo") { return true }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func plan(_ entries: [Entry], now: Date, hour: Int) -> [(fire: DateComponents, day: Day, entries: [Entry])] {
        let calendar = Calendar(identifier: .gregorian)
        let marked = Dictionary(grouping: entries.filter { $0.remind == true }, by: \.day)
        let upcoming = marked.keys.sorted().compactMap { day -> (fire: DateComponents, day: Day, entries: [Entry])? in
            let eve = day.previous
            let parts = DateComponents(calendar: calendar, year: eve.year, month: eve.month, day: eve.day, hour: hour, minute: 0)
            guard let date = calendar.date(from: parts), date > now else { return nil }
            return (parts, day, marked[day] ?? [])
        }
        return Array(upcoming.prefix(60))
    }

    static func schedule(_ entries: [Entry]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for item in plan(entries, now: Date(), hour: hour) {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "明日の予定（\(item.day.date.formatted(.dateTime.month().day().weekday()))）")
            content.body = item.entries.map { e in
                guard let note = e.note, !note.isEmpty else { return e.text }
                return e.text + "  " + String(localized: "持ち物：\(note)")
            }.joined(separator: "\n")
            content.sound = .default
            center.add(UNNotificationRequest(identifier: item.day.description, content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: item.fire, repeats: false)))
        }
    }
}
