import SwiftUI
import TateKit

struct WeekList: View {
    let start: Day
    let open: (Day) -> Void

    private var holidays: [Day: String] {
        var all = Holidays.japan(year: start.year)
        let last = start.adding(6)
        if last.year != start.year { all.merge(Holidays.japan(year: last.year)) { a, _ in a } }
        return all
    }

    var body: some View {
        let names = holidays
        let range = [start, start.adding(6)].map { $0.date.formatted(.dateTime.month().day()) }
        ScrollView {
            VStack(spacing: 10) {
                Text(verbatim: "\(range[0]) – \(range[1])")
                    .font(.subheadline.bold())
                    .foregroundStyle(Palette.soft)
                ForEach((0..<7).map { start.adding($0) }, id: \.self) { day in
                    WeekRow(day: day, holiday: names[day]) { open(day) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 96)
        }
    }
}

struct WeekRow: View {
    let day: Day
    let holiday: String?
    let open: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    Text(verbatim: "\(day.day)").font(.system(.title, design: .rounded, weight: .heavy))
                    Text(day.weekdayName).font(.caption.bold())
                }
                .frame(minWidth: 44)
                .foregroundStyle(Day.color(weekday: day.weekday, holiday: holiday != nil))
                VStack(alignment: .leading, spacing: 6) {
                    if let holiday { Text(holiday).font(.caption).foregroundStyle(Palette.sunday) }
                    ForEach(model.entries(on: day)) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Chip(entry: entry, full: true)
                            if let note = entry.note, !note.isEmpty {
                                Label(note, systemImage: "bag.fill").font(.footnote).foregroundStyle(Palette.soft)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(minHeight: 62)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.sun, lineWidth: day == model.today ? 3 : 0))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
        .accessibilityIdentifier("week.\(day.day)")
    }
}
