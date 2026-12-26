import SwiftUI
import CoreImage.CIFilterBuiltins
import TateKit

enum QR {
    private static let context = CIContext(options: [.useSoftwareRenderer: true])

    static func image(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = context.createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func prepare(_ text: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { QR.image(text) }.value
    }
}

private struct SharePageCode: View {
    let link: String
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        if let image {
            Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                .frame(maxWidth: 230).frame(maxWidth: .infinity)
                .accessibilityIdentifier("share.qr")
        } else if !failed {
            ProgressView().frame(maxWidth: .infinity, minHeight: 230)
                .task {
                    let result = await QR.prepare(link)
                    guard !Task.isCancelled else { return }
                    image = result
                    failed = result == nil
                }
        }
    }
}

struct ShareSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var poster: UIImage?
    @State private var preparingPoster = true
    @State private var page = 0
    @State private var code = ""
    @State private var codeFailed = false

    private var monthEntries: [Entry] {
        model.visible(year: model.year, month: model.month).sorted { $0.day < $1.day }
    }

    private var pages: [[Entry]] {
        var pages: [[Entry]] = []
        for entry in monthEntries {
            if let last = pages.last, last.count < ShareCode.limit, model.link(last + [entry]).count <= 900 {
                pages[pages.count - 1].append(entry)
            } else {
                pages.append([entry])
            }
        }
        return pages
    }

    var body: some View {
        NavigationStack {
            List {
                Section("この月を画像で送る") {
                    if let poster {
                        Image(uiImage: poster).resizable().scaledToFit().frame(maxHeight: 260).frame(maxWidth: .infinity)
                        ShareLink(item: Image(uiImage: poster), preview: SharePreview("#たて予定帳", image: Image(uiImage: poster))) {
                            Label("画像を送る", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("share.picture")
                    } else if preparingPoster {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 260)
                    }
                }
                Section("ほかの保護者にQRで渡す") {
                    let chunks = pages
                    if chunks.isEmpty {
                        Text("この月の予定はまだありません").font(.footnote).foregroundStyle(Palette.soft)
                    } else {
                        let current = min(page, chunks.count - 1)
                        let link = model.link(chunks[current])
                        SharePageCode(link: link).id(link)
                        Text("相手の iPhone にもこのアプリ（無料）を入れて、カメラで読み取るだけです。")
                            .font(.footnote).foregroundStyle(Palette.soft)
                        if chunks.count > 1 {
                            Picker("", selection: $page) {
                                ForEach(chunks.indices, id: \.self) { Text("\($0 + 1)/\(chunks.count)").tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }
                        ShareLink(item: link + "\n" + AppModel.storeLink + " #たて予定帳") {
                            Label("コードを送る", systemImage: "paperplane")
                        }
                    }
                }
                Section("もらったコードを読み込む") {
                    TextField("tateyotei://…", text: $code, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { code = first }
                    }
                    Button("読み込む") {
                        if let parcel = ShareCode.read(code.removingPercentEncoding ?? code) {
                            dismiss()
                            model.incoming = parcel
                        } else {
                            codeFailed = true
                        }
                    }
                    .disabled(code.isEmpty)
                    if codeFailed { Text("コードが読み取れませんでした").font(.footnote).foregroundStyle(Palette.sunday) }
                }
            }
            .navigationTitle("共有")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完了") { dismiss() } } }
            .task {
                guard preparingPoster else { return }
                let storeQR = await QR.prepare(AppModel.storeLink)
                guard !Task.isCancelled else { return }
                let renderer = ImageRenderer(content: MonthPoster(year: model.year, month: model.month, entries: monthEntries,
                                                                  storeQR: storeQR))
                renderer.scale = 3
                poster = renderer.uiImage
                preparingPoster = false
            }
        }
    }
}

struct MonthPoster: View {
    let year: Int
    let month: Int
    let entries: [Entry]
    let storeQR: UIImage?

    var body: some View {
        let holidays = Holidays.japan(year: year)
        let byDay = Dictionary(grouping: entries, by: \.day)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                Text(MonthTitle.big(year, month)).font(.system(size: 30, weight: .heavy)).foregroundStyle(Palette.blue)
                Text(MonthTitle.small(year, month)).font(.footnote).foregroundStyle(Palette.soft)
                Spacer()
            }
            .padding(.bottom, 6)
            ForEach(1...Day.length(year: year, month: month), id: \.self) { d in
                let day = Day(year, month, d)
                let holiday = holidays[day]
                HStack(spacing: 6) {
                    Text(verbatim: "\(d)").font(.system(size: 13, weight: .bold)).frame(width: 20, alignment: .trailing)
                    Text(day.weekdayName).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.6).frame(width: 22, alignment: .leading)
                    Text(([holiday].compactMap { $0 } + (byDay[day] ?? []).map(\.text)).joined(separator: "・"))
                        .font(.system(size: 12))
                        .foregroundStyle(holiday != nil ? Palette.sunday : Palette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Day.color(weekday: day.weekday, holiday: holiday != nil))
                .frame(height: 19)
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 0.5) }
            }
            HStack(spacing: 8) {
                if let storeQR {
                    Image(uiImage: storeQR).interpolation(.none).resizable().frame(width: 48, height: 48)
                }
                Text("#たて予定帳").font(.footnote.bold()).foregroundStyle(Palette.blue)
                Spacer()
            }
            .padding(.top, 8)
        }
        .padding(18)
        .frame(width: 360)
        .background(Palette.paper)
    }
}

struct ImportSheet: View {
    let parcel: ShareCode.Parcel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(parcel.entries) { e in
                HStack(alignment: .firstTextBaseline) {
                    Text(e.day.date, format: .dateTime.month().day().weekday()).font(.subheadline.bold())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text)
                        if let note = e.note { Text("持ち物：\(note)").font(.footnote).foregroundStyle(Palette.soft) }
                    }
                }
            }
            .navigationTitle("予定を受け取る")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    model.receive(parcel)
                    dismiss()
                } label: {
                    Text("\(parcel.entries.count)件を取り込む").bigButton(filled: true)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
                .accessibilityIdentifier("import.add")
            }
        }
    }
}

struct SearchView: View {
    let jump: (Day) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matches: [Entry] {
        guard !query.isEmpty else { return [] }
        return model.book.entries.filter {
            $0.text.localizedCaseInsensitiveContains(query) || ($0.note?.localizedCaseInsensitiveContains(query) ?? false)
        }
        .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            List(matches) { e in
                Button {
                    jump(e.day)
                    dismiss()
                } label: {
                    HStack {
                        Text(e.day.date, format: .dateTime.year().month().day().weekday()).font(.footnote.bold())
                        Spacer()
                        Chip(entry: e)
                    }
                }
                .foregroundStyle(Palette.ink)
            }
            .overlay {
                if query.isEmpty {
                    ContentUnavailableView("予定を検索", systemImage: "magnifyingglass", description: Text("例：運動会、歯医者"))
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("検索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } }
        }
    }
}

struct MilestoneCard: View {
    let count: Int
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false
    @State private var card: UIImage?

    var body: some View {
        VStack(spacing: 18) {
            MilestoneBadge(count: count)
                .scaleEffect(shown ? 1 : 0.3)
                .rotationEffect(.degrees(shown ? 0 : -20))
            if let card {
                ShareLink(item: Image(uiImage: card), preview: SharePreview("#たて予定帳", image: Image(uiImage: card))) {
                    Label("画像を送る", systemImage: "square.and.arrow.up").bigButton(filled: true)
                }
                .padding(.horizontal, 40)
            }
            Button("閉じる") { dismiss() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.paper)
        .presentationDetents([.medium])
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { shown = true }
            let renderer = ImageRenderer(content: VStack {
                MilestoneBadge(count: count)
                if let qr = QR.image(AppModel.storeLink) {
                    Image(uiImage: qr).interpolation(.none).resizable().frame(width: 90, height: 90)
                }
                Text("#たて予定帳").font(.headline).foregroundStyle(Palette.blue)
            }.padding(30).background(Palette.paper))
            renderer.scale = 3
            card = renderer.uiImage
        }
    }
}

struct MilestoneBadge: View {
    let count: Int

    var body: some View {
        VStack(spacing: 8) {
            Image("notebook").resizable().scaledToFit().frame(height: 120)
            Text("予定が\(count)件たまりました").font(.title2.bold()).foregroundStyle(Palette.ink)
            Text("家族の一年が、手帳に残っています。").font(.subheadline).foregroundStyle(Palette.soft)
        }
        .padding(20)
    }
}
