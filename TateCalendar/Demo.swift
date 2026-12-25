import Foundation
import TateKit

enum Demo {
    static func write(to folder: URL, today: Day) {
        let y = today.year, m = today.month
        func e(_ year: Int, _ month: Int, _ day: Int, _ text: String, _ tag: String, _ note: String? = nil) -> Entry {
            Entry(day: Day(year, month, day), text: text, tag: tag, note: note, remind: note == nil ? nil : true)
        }
        var list: [Entry] = [
            e(y, m, 1, "学力調査", "school"), e(y, m, 2, "学年集会", "school"), e(y, m, 4, "人権教室", "school"),
            e(y, m, 5, "部活", "lesson"), e(y, m, 7, "お弁当の日", "school", "お弁当・水筒"), e(y, m, 9, "学校公開", "school"),
            e(y, m, 10, "確認テスト", "school"), e(y, m, 14, "人権教室（2年）", "school"), e(y, m, 14, "歯医者 17:00", "health"),
            e(y, m, 15, "持久走大会", "school", "水筒・タオル・体操服"),
            e(y, m, 16, "生徒集会", "school"), e(y, m, 19, "ピアノ発表会", "lesson", "楽譜・上履き"), e(y, m, 22, "夜勤", "work"),
            e(y, m, 25, "終業式", "school"),
        ]
        let last: [(Int, String)] = [(3, "就学時健診"), (10, "懇談会"), (11, "運動会"), (12, "運動会予備日"), (13, "振替休業"),
                                     (18, "校外学習"), (24, "終業式")]
        for (d, text) in last where d <= Day.length(year: y - 1, month: m) {
            list.append(e(y - 1, m, d, text, "school"))
        }
        let kits = [Kit(name: "プール", items: "水着・タオル・帽子"), Kit(name: "遠足", items: "お弁当・水筒・敷物")]
        try? Store(folder: folder).save(Book(entries: list, kits: kits), today: today)
    }
}
