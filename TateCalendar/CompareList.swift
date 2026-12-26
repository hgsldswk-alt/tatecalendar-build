import SwiftUI
import TateKit

struct CompareList: View {
    let holidays: [Day: String]
    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @AppStorage("alignment") private var alignment = TateKit.Alignment.sameWeekday
    @State private var lastHolidays: [Day: String] = [:]

    private var locked: Bool {
        !shop.isPro && (model.year != model.today.year || model.month != model.today.month)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("そろえ方", selection: $alignment) {
                Text("曜日でそろえる").tag(TateKit.Alignment.sameWeekday)
                Text("日付でそろえる").tag(TateKit.Alignment.sameDate)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
            HStack(spacing: 0) {
                Text("").frame(width: 34)
                Text(verbatim: "\(model.year - 1)").frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(model.year)").frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption.bold())
            .foregroundStyle(Palette.soft)
            .padding(.horizontal, 12)
            if locked {
                VStack(spacing: 14) {
                    Image("notebook").resizable().scaledToFit().frame(height: 140)
                    Text("今月以外の対照は買い切り版で").font(.headline)
                    Button { model.paywall = true } label: { Text("くわしく見る").bigButton(filled: true) }
                        .padding(.horizontal, 48)
                        .accessibilityIdentifier("compare.unlock")
                    Spacer()
                }
                .padding(.top, 40)
            } else {
                if !model.book.entries.contains(where: { $0.day.year == model.year - 1 }) {
                    Text("去年の予定がまだありません。「設定」の「カレンダーから取り込む」で、今まで使っていたカレンダーの予定を左に表示できます。")
                        .font(.footnote).foregroundStyle(Palette.soft)
                        .padding(14)
                }
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(1...Day.length(year: model.year, month: model.month), id: \.self) { d in
                            row(Day(model.year, model.month, d))
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .task(id: model.year) { lastHolidays = Holidays.japan(year: model.year - 1) }
    }

    private func row(_ day: Day) -> some View {
        let last = alignment.lastYear(of: day)
        return HStack(spacing: 0) {
            Text(day.weekdayName)
                .font(.footnote.bold())
                .foregroundStyle(Day.color(weekday: day.weekday, holiday: holidays[day] != nil))
                .frame(width: 34)
            cell(last, holidays: lastHolidays, faded: true)
            Rectangle().fill(Palette.line).frame(width: 1)
            cell(day, holidays: holidays, faded: false)
        }
        .frame(minHeight: 40)
        .padding(.horizontal, 12)
        .background(day == model.today ? Palette.sun.opacity(0.28) : .clear)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private func cell(_ day: Day?, holidays: [Day: String], faded: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if let day {
                Text(verbatim: "\(day.day)").font(.footnote.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(Day.color(weekday: day.weekday, holiday: holidays[day] != nil))
                VStack(alignment: .leading, spacing: 2) {
                    if let name = holidays[day] { Text(name).font(.caption2).foregroundStyle(Palette.sunday) }
                    ForEach(model.entries(on: day)) { Chip(entry: $0) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity)
        .opacity(faded ? 0.8 : 1)
    }
}
