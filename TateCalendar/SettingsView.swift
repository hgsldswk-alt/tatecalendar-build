import SwiftUI
import EventKit
import TateKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @AppStorage("icloud") private var icloud = false
    @AppStorage("textSize") private var textSize = 0
    @AppStorage("remindHour") private var remindHour = 19
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            List {
                Section("買い切り版") {
                    if shop.isPro {
                        Label("購入済み。ありがとうございます！", systemImage: "checkmark.seal.fill")
                    } else {
                        Button("くわしく見る") {
                            dismiss()
                            model.paywall = true
                        }
                        Button("購入を復元") { Task { notice = await shop.restore() } }
                    }
                }
                Section("表示とお知らせ") {
                    Picker("文字の大きさ", selection: $textSize) {
                        Text("標準").tag(0)
                        Text("大きめ").tag(1)
                        Text("特大").tag(2)
                    }
                    Picker("お知らせの時刻（前の日）", selection: $remindHour) {
                        ForEach(17...22, id: \.self) { Text(verbatim: "\($0):00").tag($0) }
                    }
                        .onChange(of: remindHour) { _, _ in model.scheduleReminders() }
                }
                Section("バックアップ") {
                    LabeledContent("最後の自動保存", value: model.snapshotNames.last.map { String($0.dropLast(5)) } ?? "—")
                    NavigationLink("保存した日から戻す") { RestoreList() }
                    Toggle("iCloudにも保存", isOn: $icloud)
                        .onChange(of: icloud) { _, on in if on { model.save() } }
                    if icloud {
                        LabeledContent("最後のiCloud保存") {
                            if let date = model.cloudDate { Text(date, format: .dateTime.month().day().hour().minute()) } else { Text("—") }
                        }
                    }
                    Button("iCloudから取り込む（追加のみ）") {
                        let n = model.mergeCloud()
                        notice = String(localized: "\(n)件を追加しました")
                    }
                    Text("毎日1回、30日分をこの端末に保存します。").font(.footnote).foregroundStyle(Palette.soft)
                }
                Section("取り込み") {
                    Button("カレンダーから取り込む（去年と今年）") { Task { await importCalendar() } }
                        .accessibilityIdentifier("settings.import")
                }
                if !(model.book.tags ?? []).isEmpty {
                    Section("作ったマーク") {
                        ForEach(model.book.tags ?? []) { tag in
                            Label(tag.name, systemImage: tag.symbol)
                        }
                        .onDelete { offsets in
                            let tags = model.book.tags ?? []
                            offsets.forEach { model.deleteTag(tags[$0].id) }
                        }
                    }
                }
                if !(model.book.kits ?? []).isEmpty {
                    Section("持ち物セット") {
                        ForEach(model.book.kits ?? []) { kit in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kit.name)
                                Text(kit.items).font(.footnote).foregroundStyle(Palette.soft)
                            }
                        }
                        .onDelete { offsets in
                            let kits = model.book.kits ?? []
                            offsets.forEach { model.deleteKit(kits[$0].id) }
                        }
                    }
                }
                Section("その他") {
                    ShareLink(item: AppModel.storeLink + " #たて予定帳") { Label("友だちにすすめる", systemImage: "heart") }
                    if let qr = QR.image(AppModel.storeLink) {
                        Image(uiImage: qr).interpolation(.none).resizable().scaledToFit().frame(width: 130)
                            .frame(maxWidth: .infinity)
                    }
                    Link(destination: URL(string: "mailto:2522855586@qq.com")!) { Label("ご意見・不具合", systemImage: "envelope") }
                    Text("データはこの端末（と、オンにした場合はあなたのiCloud）だけに保存します。開発者は何も集めません。広告はありません。")
                        .font(.footnote).foregroundStyle(Palette.soft)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完了") { dismiss() } } }
            .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK") {}
            }
        }
    }

    private func importCalendar() async {
        let events = EKEventStore()
        guard (try? await events.requestFullAccessToEvents()) == true else {
            notice = String(localized: "設定アプリでカレンダーへのアクセスを許可してください")
            return
        }
        let calendar = Calendar(identifier: .gregorian)
        guard let start = calendar.date(from: DateComponents(year: model.today.year - 1, month: 1, day: 1)),
              let end = calendar.date(from: DateComponents(year: model.today.year, month: 12, day: 31, hour: 23)) else { return }
        let found = events.events(matching: events.predicateForEvents(withStart: start, end: end, calendars: nil))
        let entries = found.prefix(5000).compactMap { event -> Entry? in
            guard let title = event.title, !title.isEmpty else { return nil }
            let c = calendar.dateComponents([.year, .month, .day], from: event.startDate)
            return Entry(day: Day(c.year!, c.month!, c.day!), text: String(title.prefix(200)), tag: Tag.imported.id)
        }
        let n = model.add(Array(entries))
        notice = String(localized: "\(n)件を追加しました")
    }
}

struct RestoreList: View {
    @Environment(AppModel.self) private var model
    @State private var choice: String?

    var body: some View {
        List {
            if model.canUndoRestore {
                Button("復元する前の状態に戻す") { choice = Store.beforeRestore }
            }
            ForEach(model.snapshotNames.reversed(), id: \.self) { name in
                Button(String(name.dropLast(5))) { choice = name }
            }
        }
        .navigationTitle("保存した日から戻す")
        .confirmationDialog("この内容に戻しますか？今の内容は「復元する前の状態」として残ります。",
                            isPresented: Binding(get: { choice != nil }, set: { if !$0 { choice = nil } }), titleVisibility: .visible) {
            Button("戻す", role: .destructive) {
                if let choice { model.restore(choice) }
            }
        }
    }
}

struct PaywallView: View {
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var buying = false
    @State private var notice: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.title3) }
                        .accessibilityIdentifier("paywall.close")
                    Spacer()
                }
                Image("notebook").resizable().scaledToFit().frame(height: 170)
                Text("ずっと使える 買い切り版").font(.title2.bold())
                Text("広告なし・月額なし・アカウント不要").font(.footnote).foregroundStyle(Palette.soft)
                VStack(alignment: .leading, spacing: 12) {
                    feature("行事予定表の読み取りが何回でも")
                    feature("どの月でも去年と今年を対照")
                    feature("手帳サイズ全部で印刷")
                    feature("自分のマークを何個でも")
                }
                .padding(.vertical, 8)
                Text("無料のままでも：縦型カレンダー・メモ・祝日・バックアップ・読み取り1回・今月の対照・A5印刷")
                    .font(.caption).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                Group {
                    if let price = shop.price {
                        Button { perform { await shop.buy() } } label: {
                            Text("\(price) で購入").bigButton(filled: true)
                        }
                    } else {
                        Button {
                            perform {
                                await shop.loadPrice()
                                return shop.price == nil ? String(localized: "価格を取得できませんでした。もう一度お試しください。") : nil
                            }
                        } label: {
                            Text("価格を確認").bigButton(filled: true)
                        }
                    }
                }
                .accessibilityIdentifier("paywall.action")
                .disabled(buying)
                if buying { ProgressView() }
                if let notice { Text(notice).font(.footnote).multilineTextAlignment(.center) }
                Button("購入を復元") { perform { await shop.restore() } }
                    .font(.footnote)
                    .disabled(buying)
            }
            .padding(24)
        }
        .background(Palette.paper)
        .task { await shop.loadPrice() }
    }

    private func perform(_ action: @escaping @MainActor () async -> String?) {
        guard !buying else { return }
        buying = true
        notice = nil
        Task { @MainActor in
            notice = await action()
            buying = false
            if shop.isPro { dismiss() }
        }
    }

    private func feature(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "4E9A5A"))
            Text(text)
        }
    }
}
