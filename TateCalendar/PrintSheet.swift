import SwiftUI
import TateKit

enum PaperSize: String, CaseIterable, Identifiable {
    case a5, bible, b6, a6, mini6
    var id: String { rawValue }

    var name: String {
        switch self {
        case .a5: return "A5"
        case .bible: return String(localized: "バイブル")
        case .b6: return "B6"
        case .a6: return "A6"
        case .mini6: return String(localized: "ミニ6穴")
        }
    }

    var millimetres: CGSize {
        switch self {
        case .a5: return CGSize(width: 148, height: 210)
        case .bible: return CGSize(width: 95, height: 171)
        case .b6: return CGSize(width: 128, height: 182)
        case .a6: return CGSize(width: 105, height: 148)
        case .mini6: return CGSize(width: 80, height: 126)
        }
    }

    var points: CGSize { CGSize(width: millimetres.width * 2.8346, height: millimetres.height * 2.8346) }
}

enum MonthPDF {
    static func write(year: Int, month: Int, entries: [Entry], size: PaperSize) throws -> URL {
        let page = CGRect(origin: .zero, size: size.points)
        let holidays = Holidays.japan(year: year)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(String(format: "tate-%04d-%02d-%@.pdf", year, month, size.rawValue))
        try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { context in
            context.beginPage()
            let margin = page.width * 0.11, top = page.height * 0.035
            let width = page.width - margin - page.width * 0.04
            let days = Day.length(year: year, month: month)
            let head = page.height * 0.06
            let row = (page.height - top * 2 - head) / CGFloat(days)
            let font = min(row * 0.62, page.width * 0.042)
            draw(MonthTitle.big(year, month) + "  " + MonthTitle.small(year, month), at: CGRect(x: margin, y: top, width: width, height: head),
                 font: .boldSystemFont(ofSize: head * 0.6), color: UIColor(Palette.blue))
            for d in 1...days {
                let day = Day(year, month, d)
                let y = top + head + CGFloat(d - 1) * row
                let holiday = holidays[day]
                let color = UIColor(Day.color(weekday: day.weekday, holiday: holiday != nil))
                context.cgContext.setStrokeColor(UIColor(white: 0.75, alpha: 1).cgColor)
                context.cgContext.setLineWidth(0.4)
                context.cgContext.move(to: CGPoint(x: margin, y: y + row))
                context.cgContext.addLine(to: CGPoint(x: margin + width, y: y + row))
                context.cgContext.strokePath()
                draw("\(d)", at: CGRect(x: margin, y: y, width: font * 1.6, height: row), font: .boldSystemFont(ofSize: font), color: color)
                draw(day.weekdayName, at: CGRect(x: margin + font * 1.8, y: y, width: font * 2.2, height: row),
                     font: .systemFont(ofSize: font * 0.85), color: color)
                let text = ([holiday].compactMap { $0 } + entries.filter { $0.day == day }.map(\.text)).joined(separator: "・")
                draw(text, at: CGRect(x: margin + font * 4.2, y: y, width: width - font * 4.2, height: row),
                     font: .systemFont(ofSize: font * 0.9), color: holiday != nil ? UIColor(Palette.sunday) : .black)
            }
        }
        return url
    }

    private static func draw(_ text: String, at rect: CGRect, font: UIFont, color: UIColor) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let height = font.lineHeight
        (text as NSString).draw(in: CGRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height),
                                withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }
}

struct PrintSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var size = PaperSize.a5
    @State private var file: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("用紙サイズ") {
                    ForEach(PaperSize.allCases) { s in
                        Button {
                            if shop.isPro || s == .a5 {
                                size = s
                            } else {
                                dismiss()
                                model.paywall = true
                            }
                        } label: {
                            HStack {
                                Text(s.name)
                                Text("\(Int(s.millimetres.width))×\(Int(s.millimetres.height))mm").font(.footnote).foregroundStyle(Palette.soft)
                                Spacer()
                                if s == size { Image(systemName: "checkmark") }
                                if !shop.isPro && s != .a5 { Image(systemName: "lock.fill").foregroundStyle(Palette.soft) }
                            }
                        }
                        .foregroundStyle(Palette.ink)
                    }
                }
                if let file {
                    ShareLink(item: file) { Label("PDFを印刷・保存", systemImage: "printer") }
                        .accessibilityIdentifier("print.share")
                }
            }
            .navigationTitle("手帳サイズで印刷")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完了") { dismiss() } } }
            .task(id: size) {
                let entries = model.visible(year: model.year, month: model.month)
                file = try? MonthPDF.write(year: model.year, month: model.month, entries: entries, size: size)
            }
        }
    }
}
