import SwiftUI
import StoreKit
import WidgetKit
import TateKit

@MainActor @Observable
final class AppModel {
    private(set) var book = Book()
    private(set) var problem: Store.Problem?
    var restoredFrom: String?
    var year: Int
    var month: Int
    var fresh: [UUID] = []
    var incoming: ShareCode.Parcel?
    var paywall = false
    var milestone: Int?
    var hidden = AppModel.initialHiddenTags() {
        didSet {
            let ids = Array(hidden)
            UserDefaults.standard.set(ids, forKey: "hiddenTags")
            UserDefaults(suiteName: Shared.group)?.set(ids, forKey: "hiddenTags")
            scheduleReminders()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private(set) var today: Day
    private var store: Store
    private let cloud = NSUbiquitousKeyValueStore.default

    private static func initialHiddenTags() -> Set<String> {
        let shared = UserDefaults(suiteName: Shared.group)
        let ids = shared?.stringArray(forKey: "hiddenTags") ?? UserDefaults.standard.stringArray(forKey: "hiddenTags") ?? []
        if shared?.object(forKey: "hiddenTags") == nil { shared?.set(ids, forKey: "hiddenTags") }
        return Set(ids)
    }

    var reminderEntries: [Entry] {
        book.entries.filter { !hidden.contains($0.tag ?? "school") }
    }

    func scheduleReminders() { Reminders.schedule(reminderEntries) }

    init(folder: URL = Shared.folder, today: Day = Shared.today()) {
        self.today = today
        year = today.year
        month = today.month
        store = Store(folder: folder)
        load()
    }

    func load() {
        do {
            let (loaded, restored) = try store.load()
            book = loaded
            restoredFrom = restored
            problem = nil
        } catch let p as Store.Problem {
            problem = p
        } catch {
            problem = .unreadable
        }
    }

    func save() {
        guard problem == nil else { return }
        try? store.save(book, today: today)
        if UserDefaults.standard.bool(forKey: "icloud") { pushCloud() }
        scheduleReminders()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func refreshToday() {
        let now = Shared.today()
        if now != today && !ProcessInfo.processInfo.arguments.contains("-today") {
            today = now
        }
    }


    func entries(on day: Day) -> [Entry] { book.entries(on: day).filter { !hidden.contains($0.tag ?? "school") } }

    func visible(year: Int, month: Int) -> [Entry] {
        book.entries.filter { $0.day.year == year && $0.day.month == month && !hidden.contains($0.tag ?? "school") }
    }

    var recent: [Entry] {
        var seen = Set<String>(), list: [Entry] = []
        for e in book.entries.reversed() where e.tag != Tag.imported.id && seen.insert(e.text).inserted {
            list.append(e)
            if list.count == 8 { break }
        }
        return list
    }

    @discardableResult
    func add(_ entries: [Entry]) -> Int {
        let before = book.entries.count
        let known = Set(book.entries.map(\.id))
        let added = book.merge(entries)
        fresh = book.entries.filter { !known.contains($0.id) }.sorted { $0.day < $1.day }.map(\.id)
        save()
        if before < 100 && book.entries.count >= 100 { milestone = 100 }
        if before < 365 && book.entries.count >= 365 { milestone = 365 }
        return added
    }

    func add(_ entry: Entry, weeklyUntil end: Day?) {
        guard let end else {
            add([entry])
            return
        }
        let series = UUID()
        add(entry.day.weekly(until: end).map {
            Entry(day: $0, text: entry.text, tag: entry.tag, note: entry.note, remind: entry.remind, series: series)
        })
    }

    func update(_ entry: Entry) {
        guard let i = book.entries.firstIndex(where: { $0.id == entry.id }) else { return }
        if entry.text.trimmingCharacters(in: .whitespaces).isEmpty {
            book.entries.remove(at: i)
        } else {
            book.entries[i] = entry
        }
        save()
    }

    func delete(_ id: UUID) {
        book.entries.removeAll { $0.id == id }
        save()
    }

    func move(_ id: UUID, to day: Day) {
        guard let i = book.entries.firstIndex(where: { $0.id == id }) else { return }
        book.entries[i].day = day
        book.entries[i].series = nil
        save()
        fresh = [id]
    }

    func delete(series: UUID, from day: Day) {
        book.entries.removeAll { $0.series == series && $0.day >= day }
        save()
    }

    func addKit(_ kit: Kit) {
        book.kits = (book.kits ?? []) + [kit]
        save()
    }

    func deleteKit(_ id: UUID) {
        book.kits?.removeAll { $0.id == id }
        save()
    }

    func addTag(_ tag: Tag) {
        book.tags = (book.tags ?? []) + [tag]
        save()
    }

    func deleteTag(_ id: String) {
        book.tags?.removeAll { $0.id == id }
        save()
    }

    func show(_ day: Day) {
        year = day.year
        month = day.month
    }

    func step(_ delta: Int) {
        let total = year * 12 + (month - 1) + delta
        year = total / 12
        month = total % 12 + 1
    }


    var snapshotNames: [String] { store.snapshotNames() }
    var canUndoRestore: Bool { FileManager.default.fileExists(atPath: store.folder.appendingPathComponent(Store.beforeRestore).path) }

    func restore(_ name: String) {
        if let restored = try? store.restore(name, today: today) {
            book = restored
            problem = nil
            scheduleReminders()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func pushCloud() {
        guard let data = try? JSONEncoder().encode(book), data.count < 900_000 else { return }
        cloud.set(data, forKey: "book")
        cloud.set(Date().timeIntervalSince1970, forKey: "savedAt")
    }

    var cloudDate: Date? {
        let t = cloud.double(forKey: "savedAt")
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    func mergeCloud() -> Int {
        cloud.synchronize()
        guard let data = cloud.data(forKey: "book"), let other = try? JSONDecoder().decode(Book.self, from: data) else { return 0 }
        addMarks(other.tags ?? [], received: false)
        let kits = (other.kits ?? []).filter { k in !(book.kits ?? []).contains { $0.id == k.id } }
        if !kits.isEmpty { book.kits = (book.kits ?? []) + kits }
        return add(other.entries)
    }

    private func addMarks(_ marks: [Tag], received: Bool = true) {
        let new = marks.filter { t in !book.allTags.contains { $0.id == t.id } }.map { mark -> Tag in
            var copy = mark
            if received { copy.shared = true }
            return copy
        }
        if !new.isEmpty { book.tags = (book.tags ?? []) + new }
    }


    func open(_ url: URL) {
        guard url.scheme == "tateyotei",
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "c" })?.value,
              let parcel = ShareCode.read(code) else { return }
        incoming = parcel
    }

    func receive(_ parcel: ShareCode.Parcel) {
        addMarks(parcel.tags)
        add(parcel.entries)
    }

    func link(_ entries: [Entry]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~:")
        let code = ShareCode.make(entries, tags: book.tags ?? [])
        return "tateyotei://add?c=" + (code.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
    }

    static var storeLink: String {
        let id = Bundle.main.object(forInfoDictionaryKey: "AppStoreID") as? String ?? ""
        return "https://apps.apple.com/app/id" + id
    }
}

@MainActor @Observable
final class Shop {
    static let product = "com.hgsldswk.tatecalendar.pro"
    static let freeScans = 1
    static let freeTags = 2

    private(set) var isPro = false
    var price: String? { item?.displayPrice }
    var scans: Int = UserDefaults.standard.integer(forKey: "scans") {
        didSet { UserDefaults.standard.set(scans, forKey: "scans") }
    }
    private var item: Product?
    private var priceRequest: Task<Product?, Never>?
    private var updates: Task<Void, Never>?

    init() {
        if ProcessInfo.processInfo.arguments.contains("-pro") { isPro = true }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    var canScan: Bool { isPro || scans < Shop.freeScans }

    func refresh() async {
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, t.productID == Shop.product, t.revocationDate == nil {
                isPro = true
                return
            }
        }
        if !ProcessInfo.processInfo.arguments.contains("-pro") { isPro = false }
    }

    func loadPrice() async {
        guard item == nil else { return }
        if let priceRequest {
            item = await priceRequest.value
            return
        }
        let request = Task { try? await Product.products(for: [Shop.product]).first }
        priceRequest = request
        item = await request.value
        priceRequest = nil
    }

    func buy() async -> String? {
        guard let item else { return String(localized: "価格を取得できませんでした。もう一度お試しください。") }
        guard let result = try? await item.purchase() else {
            return String(localized: "購入を確認できませんでした。しばらくしてから購入を復元してください。")
        }
        switch result {
        case .success(.verified(let t)) where t.productID == Shop.product && t.revocationDate == nil:
            await t.finish()
            isPro = true
            return nil
        case .userCancelled:
            return nil
        case .pending:
            return String(localized: "購入の承認を待っています。")
        default:
            return String(localized: "購入を確認できませんでした。しばらくしてから購入を復元してください。")
        }
    }

    func restore() async -> String? {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return nil
        } catch {
            return String(localized: "購入を確認できませんでした。しばらくしてから購入を復元してください。")
        }
        await refresh()
        return isPro ? nil : String(localized: "復元できる購入はありません。")
    }
}
