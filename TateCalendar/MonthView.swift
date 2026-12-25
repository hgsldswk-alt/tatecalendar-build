import SwiftUI
import StoreKit
import TateKit

struct MonthView: View {
    enum Sheet: Identifiable {
        case day(Day), scan, search, share, print, settings
        var id: String {
            switch self {
            case .day(let d): return d.description
            case .scan: return "scan"
            case .search: return "search"
            case .share: return "share"
            case .print: return "print"
            case .settings: return "settings"
            }
        }
    }

    enum Mode { case month, week, compare }

    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @State private var sheet: Sheet?
    @State private var mode: Mode = ProcessInfo.processInfo.arguments.contains("-compare") ? .compare : .month
    @State private var weekStart: Day?
    @AppStorage("overview") private var overview = false
    @State private var holidays: [Day: String] = [:]

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            header
            if let problem = model.problem { ProblemBanner(problem: problem) { sheet = .settings } }
            if !model.hidden.isEmpty {
                Banner(text: String(localized: "一部のマークを非表示にしています"), color: Palette.sun) { model.hidden = [] }
            }
            if let name = model.restoredFrom {
                Banner(text: String(localized: "\(String(name.dropLast(5)))の自動バックアップから戻しました"), color: Palette.sun) {
                    model.restoredFrom = nil
                }
            }
            switch mode {
            case .compare:
                CompareList(holidays: holidays)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            case .week:
                WeekList(start: week) { sheet = .day($0) }
                    .transition(.opacity)
            case .month:
                if overview {
                    OverviewList(year: model.year, month: model.month, holidays: holidays) { sheet = .day($0) }
                        .padding(.bottom, 72)
                        .transition(.opacity)
                } else {
                    list
                        .transition(.opacity)
                }
            }
        }
        .background(Palette.paper.ignoresSafeArea())
        .overlay(alignment: .bottom) { scanButton }
        .gesture(DragGesture(minimumDistance: 40).onEnded { value in
            if abs(value.translation.width) > abs(value.translation.height) * 1.5 {
                withAnimation(.easeInOut(duration: 0.2)) { turn(value.translation.width < 0 ? 1 : -1) }
            }
        })
        .task(id: model.year) { holidays = Holidays.japan(year: model.year) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .day(let day): DayEditor(day: day).presentationDetents([.medium, .large])
            case .scan: ScanFlow { count in finished(count) }
            case .search: SearchView { model.show($0); weekStart = nil; mode = .month }
            case .share: ShareSheet()
            case .print: PrintSheet()
            case .settings: SettingsView()
            }
        }
        .sheet(isPresented: $model.paywall) { PaywallView() }
        .sheet(item: Binding(get: { model.incoming.map(Incoming.init) }, set: { if $0 == nil { model.incoming = nil } })) {
            ImportSheet(parcel: $0.parcel)
        }
        .sheet(item: Binding(get: { model.milestone.map(Milestone.init) }, set: { if $0 == nil { model.milestone = nil } })) {
            MilestoneCard(count: $0.count)
        }
    }

    private var week: Day {
        if let weekStart { return weekStart }
        let today = model.today
        let anchor = today.year == model.year && today.month == model.month ? today : Day(model.year, model.month, 1)
        return anchor.startOfWeek((Calendar.current.firstWeekday + 5) % 7)
    }

    private func turn(_ delta: Int) {
        if mode == .week {
            let next = week.adding(7 * delta)
            weekStart = next
            model.show(next.adding(3))
        } else {
            model.step(delta)
        }
    }

    private func modeButton(_ title: LocalizedStringKey, _ target: Mode, _ id: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                weekStart = nil
                mode = mode == target ? .month : target
            }
        } label: {
            Text(title)
                .font(.subheadline.bold())
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(mode == target ? Palette.blue : .clear, in: Capsule())
                .foregroundStyle(mode == target ? .white : Palette.blue)
                .overlay(Capsule().stroke(Palette.blue, lineWidth: 1.5))
        }
        .accessibilityIdentifier(id)
    }

    private func finished(_ count: Int) {
        mode = .month
        guard count > 0 else { return }
        let done = UserDefaults.standard.integer(forKey: "imports") + 1
        UserDefaults.standard.set(done, forKey: "imports")
        if done == 2 {
            Task { try? await Task.sleep(for: .seconds(2)); requestReview() }
        }
    }

    private var header: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Button { withAnimation { turn(-1) } } label: { Image(systemName: "chevron.left") }
                .accessibilityIdentifier("month.prev")
            Text(MonthTitle.big(model.year, model.month))
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(Palette.blue)
                .contentTransition(.numericText())
                .accessibilityIdentifier("month.title")
            Text(MonthTitle.small(model.year, model.month))
                .font(.footnote)
                .foregroundStyle(Palette.soft)
                .lineLimit(1)
            Button { withAnimation { turn(1) } } label: { Image(systemName: "chevron.right") }
                .accessibilityIdentifier("month.next")
            Spacer(minLength: 4)
            modeButton("週", .week, "month.week")
            modeButton("去年", .compare, "month.compare")
            Menu {
                Button { sheet = .search } label: { Label("検索", systemImage: "magnifyingglass") }
                Button {
                    withAnimation { overview.toggle(); mode = .month }
                } label: {
                    Label(overview ? "1日ずつ大きく表示" : "1か月を1画面で", systemImage: overview ? "list.bullet" : "rectangle.grid.1x2")
                }
                Menu {
                    ForEach(model.book.allTags) { tag in
                        Toggle(tag.name, isOn: Binding(get: { !model.hidden.contains(tag.id) },
                                                       set: { if $0 { model.hidden.remove(tag.id) } else { model.hidden.insert(tag.id) } }))
                    }
                } label: {
                    Label("表示するマーク", systemImage: "line.3.horizontal.decrease.circle")
                }
                Button { sheet = .share } label: { Label("共有・QRコード", systemImage: "square.and.arrow.up") }
                Button { sheet = .print } label: { Label("手帳サイズで印刷", systemImage: "printer") }
                Button { sheet = .settings } label: { Label("設定・バックアップ", systemImage: "gearshape") }
                Button { withAnimation { weekStart = nil; model.show(model.today) } } label: { Label("今月へ", systemImage: "calendar") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
            }
            .accessibilityIdentifier("month.menu")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var days: [Day] {
        (1...Day.length(year: model.year, month: model.month)).map { Day(model.year, model.month, $0) }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if model.today.year == model.year && model.today.month == model.month {
                        TodayCard(holiday: holidays[model.today]) { sheet = .day(model.today) }
                    }
                    ForEach(days, id: \.self) { day in
                        DayRow(day: day, holiday: holidays[day]) { sheet = .day(day) }
                            .id(day)
                    }
                }
                .padding(.bottom, 96)
            }
            .onChange(of: model.fresh) { _, ids in
                guard let first = ids.first, let day = model.book.entries.first(where: { $0.id == first })?.day else { return }
                model.show(day)
                withAnimation { proxy.scrollTo(day, anchor: .center) }
            }
        }
    }

    @ViewBuilder private var scanButton: some View {
        if mode != .compare {
            Button {
                if shop.canScan { sheet = .scan } else { model.paywall = true }
            } label: {
                Label("行事予定表を撮る", systemImage: "doc.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Palette.sun, in: Capsule())
                    .foregroundStyle(Palette.ink)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .accessibilityIdentifier("month.scan")
        }
    }
}

struct OverviewList: View {
    let year: Int
    let month: Int
    let holidays: [Day: String]
    let open: (Day) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { geo in
            let count = Day.length(year: year, month: month)
            let height = geo.size.height / CGFloat(count)
            let size = min(14, max(9, height * 0.55))
            VStack(spacing: 0) {
                ForEach(1...count, id: \.self) { d in
                    row(Day(year, month, d), size: size)
                        .frame(height: height)
                }
            }
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("month.overview")
    }

    private func row(_ day: Day, size: CGFloat) -> some View {
        let holiday = holidays[day]
        return Button { open(day) } label: {
            HStack(spacing: 6) {
                Text(verbatim: "\(day.day)")
                    .font(.system(size: size + 1, weight: .bold, design: .rounded))
                    .frame(width: 22, alignment: .trailing)
                Text(day.weekdayName)
                    .font(.system(size: size - 1, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 24, alignment: .leading)
                if let holiday { Text(holiday).font(.system(size: size - 1)).foregroundStyle(Palette.sunday).lineLimit(1) }
                ForEach(model.entries(on: day)) { entry in
                    Text(entry.text)
                        .font(.system(size: size))
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .background(Color(hex: model.book.tag(entry.tag).color), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(Palette.ink)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Day.color(weekday: day.weekday, holiday: holiday != nil))
            .frame(maxHeight: .infinity)
            .background(day == model.today ? Palette.sun.opacity(0.35) : .clear)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 0.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("all.\(day.day)")
    }
}

struct Incoming: Identifiable {
    let parcel: ShareCode.Parcel
    var id: Int { parcel.entries.map(\.id).hashValue }
}

struct Milestone: Identifiable {
    let count: Int
    var id: Int { count }
}

enum MonthTitle {
    static let wafu = ["睦月", "如月", "弥生", "卯月", "皐月", "水無月", "文月", "葉月", "長月", "神無月", "霜月", "師走"]

    private static var japanese: Bool { Locale.current.language.languageCode?.identifier == "ja" }

    static func big(_ year: Int, _ month: Int) -> String {
        if japanese { return "\(month)月" }
        let formatter = DateFormatter()
        formatter.locale = .current
        return formatter.shortStandaloneMonthSymbols[month - 1]
    }

    static func small(_ year: Int, _ month: Int) -> String {
        japanese ? "\(year) \(wafu[month - 1])" : "\(year)"
    }
}

struct Chip: View {
    let entry: Entry
    var full = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let tag = model.book.tag(entry.tag)
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(entry.text).lineLimit(full ? nil : 2)
            if entry.remind == true { Image(systemName: "bell.fill").font(.caption2).foregroundStyle(Palette.blue) }
        }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Color(hex: tag.color), in: RoundedRectangle(cornerRadius: 9))
            .foregroundStyle(Palette.ink)
    }
}

struct DayRow: View {
    let day: Day
    let holiday: String?
    let open: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = true
    @State private var bounce = false

    private var entries: [Entry] { model.entries(on: day) }

    private var freshDelay: Double? {
        guard let first = entries.first(where: { model.fresh.contains($0.id) }),
              let index = model.fresh.firstIndex(of: first.id) else { return nil }
        return Double(index) * 0.04
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Text("\(day.day)")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .frame(minWidth: 34, alignment: .trailing)
                    .scaleEffect(bounce ? 1.35 : 1)
                Text(day.weekdayName)
                    .font(.footnote.weight(.semibold))
                    .frame(minWidth: 26, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    if let holiday { Text(holiday).font(.caption2).foregroundStyle(Palette.sunday) }
                    if !entries.isEmpty {
                        FlowLayout(spacing: 5) {
                            ForEach(entries) { Chip(entry: $0) }
                        }
                        .scaleEffect(shown ? 1 : 0.4, anchor: .leading)
                        .opacity(shown ? 1 : 0)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Day.color(weekday: day.weekday, holiday: holiday != nil))
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(day == model.today ? Palette.sun.opacity(0.28) : .clear)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day.\(day.day)")
        .onAppear { animateIfFresh() }
        .onChange(of: model.fresh) { _, _ in animateIfFresh() }
    }

    private func animateIfFresh() {
        guard let delay = freshDelay, !reduceMotion else { return }
        shown = false
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(0.15 + delay)) { shown = true }
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5).delay(0.4 + delay)) { bounce = true }
        withAnimation(.easeOut(duration: 0.25).delay(0.65 + delay)) { bounce = false }
    }
}

struct TodayCard: View {
    let holiday: String?
    let open: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let day = model.today
        let entries = model.entries(on: day)
        Button(action: open) {
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    Text("今日").font(.caption).foregroundStyle(Palette.soft)
                    Text("\(day.day)").font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.blue)
                    Text(day.weekdayName).font(.caption)
                }
                .frame(minWidth: 56)
                VStack(alignment: .leading, spacing: 6) {
                    if let holiday { Text(holiday).font(.caption).foregroundStyle(Palette.sunday) }
                    if entries.isEmpty {
                        Text("予定はありません。タップして書く").font(.subheadline).foregroundStyle(Palette.soft)
                    } else {
                        ForEach(entries) { Chip(entry: $0) }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.07), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .accessibilityIdentifier("month.today")
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(bounds.width, subviews)
        for (i, origin) in rows.origins.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return (origins, widest, y + line)
    }
}

struct Banner: View {
    let text: String
    let color: Color
    let close: () -> Void

    var body: some View {
        HStack {
            Text(text).font(.footnote)
            Spacer()
            Button(action: close) { Image(systemName: "xmark") }
        }
        .padding(10)
        .background(color.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }
}

struct ProblemBanner: View {
    let problem: Store.Problem
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 4) {
                Text("データが読めませんでした").font(.subheadline.bold()).foregroundStyle(Palette.sunday)
                if case .newer = problem {
                    Text("新しいバージョンで保存されたデータです。アプリを更新してください。今は保存しません。").font(.caption)
                } else {
                    Text("設定の自動バックアップから戻せます。壊れたファイルは残します。").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.sunday, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }
}
