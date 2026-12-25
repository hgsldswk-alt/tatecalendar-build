import SwiftUI
import WidgetKit
import TateKit

struct DayLine: Identifiable {
    let day: Day
    let holiday: String?
    let texts: [(String, String)]
    var id: Day { day }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let lines: [DayLine]
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), lines: [DayLine(day: Shared.today(), holiday: nil, texts: [(String(localized: "運動会"), "CFDFF7")])])
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(load(Shared.today(), date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600 + 60)
        completion(Timeline(entries: [load(Shared.today(), date: now)], policy: .after(midnight)))
    }

    private func load(_ today: Day, date: Date) -> TodayEntry {
        let url = Shared.folder.appendingPathComponent("book.json")
        let book = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Book.self, from: $0) } ?? Book()
        var days = [today]
        for _ in 1..<4 { days.append(days[days.count - 1].next) }
        let holidays = Holidays.japan(year: today.year).merging(Holidays.japan(year: today.year + 1)) { a, _ in a }
        let hidden = Set(UserDefaults(suiteName: Shared.group)?.stringArray(forKey: "hiddenTags") ?? [])
        let lines = days.map { d in
            let visible = book.entries(on: d).filter { !hidden.contains($0.tag ?? "school") }
            return DayLine(day: d, holiday: holidays[d], texts: visible.map { ($0.text, book.tag($0.tag).color) })
        }
        return TodayEntry(date: date, lines: lines)
    }
}

struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let first = entry.lines[0]
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("\(first.day.day)(\(first.day.weekdayName))").font(.headline)
                if first.texts.isEmpty { Text("予定なし") }
                ForEach(first.texts.prefix(2).map(\.0), id: \.self) { Text($0).lineLimit(1) }
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(first.day.day)").font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(Palette.blue)
                    Text(first.day.weekdayName).font(.headline)
                        .foregroundStyle(Day.color(weekday: first.day.weekday, holiday: first.holiday != nil))
                }
                if let holiday = first.holiday { Text(holiday).font(.caption2).foregroundStyle(Palette.sunday) }
                if first.texts.isEmpty { Text("予定なし").font(.caption).foregroundStyle(Palette.soft) }
                ForEach(Array(first.texts.prefix(3).enumerated()), id: \.offset) { _, item in chip(item) }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 0) {
                ForEach(entry.lines) { line in
                    HStack(spacing: 8) {
                        Text("\(line.day.day)").font(.system(size: 17, weight: .bold, design: .rounded)).frame(width: 24, alignment: .trailing)
                        Text(line.day.weekdayName).font(.caption).lineLimit(1).minimumScaleFactor(0.5).frame(width: 18)
                        if let holiday = line.holiday { Text(holiday).font(.caption2).foregroundStyle(Palette.sunday).lineLimit(1) }
                        ForEach(Array(line.texts.prefix(2).enumerated()), id: \.offset) { _, item in chip(item) }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Day.color(weekday: line.day.weekday, holiday: line.holiday != nil))
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }

    private func chip(_ item: (String, String)) -> some View {
        Text(item.0)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(hex: item.1), in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(Palette.ink)
    }
}

@main
struct TateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: Provider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(Palette.paper, for: .widget)
        }
        .configurationDisplayName("今日の予定")
        .description("今日とこれからの予定を縦に表示します。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
