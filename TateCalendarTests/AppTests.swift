import XCTest
import TateKit
@testable import TateCalendar

@MainActor
final class AppTests: XCTestCase {
    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    func testNoStoreProductDoesNotOfferFallbackPriceOrPurchase() async {
        let shop = Shop()
        XCTAssertNil(shop.price)
        let message = await shop.buy()
        XCTAssertNotNil(message)
        XCTAssertNil(shop.price)
    }

    func testAddEditDeleteAndReload() {
        let dir = folder()
        let model = AppModel(folder: dir, today: Day(2026, 12, 14))
        let e = Entry(day: Day(2026, 12, 14), text: "運動会", tag: "school")
        XCTAssertEqual(model.add([e, e]), 1)
        XCTAssertEqual(model.fresh.count, 1)
        var changed = model.book.entries[0]
        changed.text = "運動会（雨天順延）"
        model.update(changed)
        XCTAssertEqual(AppModel(folder: dir, today: Day(2026, 12, 14)).book.entries.map(\.text), ["運動会（雨天順延）"])
        changed.text = "  "
        model.update(changed)
        XCTAssertTrue(model.book.entries.isEmpty)
    }

    func testShareLinkRoundTrip() async throws {
        let model = AppModel(folder: folder(), today: Day(2026, 12, 14))
        let list = (1...20).map { Entry(day: Day(2026, 12, $0), text: "授業参観 + 懇談会 / \($0)", tag: "school") }
        let url = try XCTUnwrap(URL(string: model.link(list)))
        model.open(url)
        XCTAssertEqual(model.incoming?.entries.map(\.text), list.map(\.text))
        let code = await QR.prepare(url.absoluteString)
        XCTAssertNotNil(code?.cgImage)
        let storeCode = await QR.prepare(AppModel.storeLink)
        XCTAssertNotNil(storeCode?.cgImage)
        XCTAssertNotEqual(code?.size, storeCode?.size)
    }

    func testReceivingAParcelBringsItsMarks() throws {
        let sender = AppModel(folder: folder(), today: Day(2026, 12, 14))
        let mark = Tag(id: "lunch", name: "給食当番", color: "F9D6CD", symbol: "fork.knife")
        sender.addTag(mark)
        sender.add([Entry(day: Day(2026, 12, 15), text: "給食当番", tag: "lunch", note: "白衣")])
        let receiver = AppModel(folder: folder(), today: Day(2026, 12, 14))
        receiver.open(try XCTUnwrap(URL(string: sender.link(sender.book.entries))))
        receiver.receive(try XCTUnwrap(receiver.incoming))
        XCTAssertEqual(receiver.book.tag("lunch").name, mark.name)
        XCTAssertEqual(receiver.book.tag("lunch").shared, true)
        XCTAssertEqual(receiver.book.entries.first?.note, "白衣")
    }

    func testWeeklyRepeatCanBeDeletedFromADayOn() {
        let model = AppModel(folder: folder(), today: Day(2026, 12, 14))
        model.add(Entry(day: Day(2027, 3, 3), text: "ピアノ"), weeklyUntil: Day(2027, 3, 3).schoolYearEnd)
        XCTAssertEqual(model.book.entries.count, 5)
        let series = model.book.entries.compactMap(\.series)
        XCTAssertEqual(Set(series).count, 1)
        model.delete(series: series[0], from: Day(2027, 3, 17))
        XCTAssertEqual(model.book.entries.map(\.day), [Day(2027, 3, 3), Day(2027, 3, 10)])
    }

    func testHidingAMarkAndMovingAnEntry() {
        let model = AppModel(folder: folder(), today: Day(2026, 12, 14))
        model.hidden = []
        model.add([Entry(day: Day(2026, 12, 14), text: "歯医者", tag: "health"), Entry(day: Day(2026, 12, 14), text: "遠足", tag: "school")])
        model.hidden = ["health"]
        XCTAssertEqual(model.entries(on: Day(2026, 12, 14)).map(\.text), ["遠足"])
        XCTAssertEqual(model.reminderEntries.map(\.text), ["遠足"])
        if let shared = UserDefaults(suiteName: Shared.group) {
            XCTAssertEqual(shared.stringArray(forKey: "hiddenTags"), ["health"])
        }
        XCTAssertEqual(model.book.entries(on: Day(2026, 12, 14)).count, 2)
        XCTAssertEqual(model.visible(year: 2026, month: 12).map(\.text), ["遠足"])
        model.hidden = []
        let trip = model.book.entries.first { $0.text == "遠足" }!
        model.move(trip.id, to: Day(2026, 12, 18))
        XCTAssertEqual(model.entries(on: Day(2026, 12, 18)).map(\.text), ["遠足"])
        XCTAssertEqual(model.recent.map(\.text).sorted(), ["歯医者", "遠足"].sorted())
    }

    func testReminderIsTheEveningBefore() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        let list = [Entry(day: Day(2026, 12, 15), text: "持久走大会", remind: true),
                    Entry(day: Day(2026, 12, 14), text: "過去", remind: true),
                    Entry(day: Day(2027, 1, 1), text: "元日", remind: true),
                    Entry(day: Day(2026, 12, 20), text: "通知なし")]
        let plan = Reminders.plan(list, now: now, hour: 19)
        XCTAssertEqual(plan.map { $0.day }, [Day(2026, 12, 15), Day(2027, 1, 1)])
        XCTAssertEqual(plan.first?.fire.day, 14)
        XCTAssertEqual(plan.last?.fire.year, 2026)
    }

    func testPrintEverySize() throws {
        let entries = [Entry(day: Day(2026, 12, 1), text: "学力調査", tag: "school")]
        for size in PaperSize.allCases {
            let url = try MonthPDF.write(year: 2026, month: 12, entries: entries, size: size)
            let data = try Data(contentsOf: url)
            XCTAssertTrue(data.starts(with: Data("%PDF".utf8)), size.rawValue)
        }
    }

    func testReadSampleSchedule() async throws {
        let image = try XCTUnwrap(UIImage(named: "sampleSchedule"))
        let found = try await Scanner.read(image, flatten: false, today: Day(2026, 11, 28))
        let result = try XCTUnwrap(found)
        let rows = result.rows.filter { !$0.text.isEmpty }
        XCTAssertEqual(result.month, 12)
        XCTAssertGreaterThanOrEqual(rows.count, 14)
        let text = { (d: Int) in result.rows.first { $0.day == d }?.text ?? "" }
        XCTAssertTrue(text(4).contains("人権"), text(4))
        XCTAssertTrue(text(24).contains("終業式"), text(24))
    }
}
