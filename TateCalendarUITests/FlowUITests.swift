import XCTest

final class FlowUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }

    private func launch(_ extra: [String] = [], language: String = "ja") {
        app.terminate()
        let locale = ["ja": "ja_JP", "en": "en_US", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "ko": "ko_KR"]
        let zone = ["ja": "Asia/Tokyo", "en": "America/Chicago", "zh-Hans": "Asia/Shanghai", "zh-Hant": "Asia/Taipei", "ko": "Asia/Seoul"]
        app.launchArguments = ["-demo", "-today", "2026-12-14", "-AppleLanguages", "(\"\(language)\")",
                               "-AppleLocale", locale[language]!] + extra
        app.launchEnvironment["TZ"] = zone[language]!
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, _ timeout: TimeInterval = 15) {
        let target = element(id)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), id)
        target.tap()
    }

    private func shot(_ name: String) {
        sleep(1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func requireShareReady() {
        XCTAssertTrue(element("share.picture").waitForExistence(timeout: 15), "Monthly image is missing")
        XCTAssertTrue(element("share.qr").waitForExistence(timeout: 15), "Schedule QR is missing")
    }

    func testStoreScreens() {
        captureStore([("ja", "1か月を1画面で", "1日ずつ大きく表示", "共有・QRコード"),
                      ("en", "Whole month on one screen", "Larger day-by-day list", "Share & QR code")])
    }

    func testChineseStoreScreens() {
        captureStore([("zh-Hans", "一屏看整月", "按天大字显示", "分享和二维码"),
                      ("zh-Hant", "一頁看整月", "按天大字顯示", "分享與 QR Code")])
    }

    func testKoreanStoreScreens() {
        captureStore([("ko", "한 화면에 한 달", "날짜별로 크게 보기", "공유·QR 코드")])
    }

    private func captureStore(_ cases: [(String, String, String, String)]) {
        for (language, overview, list, share) in cases {
            launch(language: language)
            XCTAssertTrue(element("month.today").waitForExistence(timeout: 15))
            shot("store-\(language)-01-month")
            tap("month.scan")
            XCTAssertTrue(element("scan.sample").waitForExistence(timeout: 10))
            shot("flow-\(language)-scan-start")
            tap("scan.sample")
            XCTAssertTrue(element("review.add").waitForExistence(timeout: 90))
            shot("store-\(language)-02-review")
            tap("review.add")
            XCTAssertTrue(element("month.today").waitForExistence(timeout: 10))
            shot("flow-\(language)-added")
            tap("month.compare")
            shot("store-\(language)-03-compare")
            tap("month.compare")
            tap("day.19")
            XCTAssertTrue(element("editor.done").waitForExistence(timeout: 10))
            shot("flow-\(language)-editor")
            tap("editor.done")
            tap("month.week")
            XCTAssertTrue(element("week.15").waitForExistence(timeout: 10))
            shot("store-\(language)-05-week")
            tap("month.week")
            tap("month.menu")
            tap(overview)
            XCTAssertTrue(element("all.31").waitForExistence(timeout: 10))
            shot("store-\(language)-06-overview")
            tap("month.menu")
            tap(list)
            tap("month.menu")
            tap(share)
            requireShareReady()
            shot("store-\(language)-04-share")
        }
    }

    func testPaidGates() {
        launch()
        tap("month.next")
        tap("month.compare")
        tap("compare.unlock")
        XCTAssertTrue(element("paywall.close").waitForExistence(timeout: 10))
        XCTAssertTrue(element("paywall.action").waitForExistence(timeout: 10))
        shot("flow-ja-paywall")  // "flow-" names are exported; used as the in-app purchase review screenshot
        tap("paywall.close")
        tap("month.compare")
        tap("month.menu")
        tap("手帳サイズで印刷")
        XCTAssertTrue(element("print.share").waitForExistence(timeout: 15))
        shot("flow-ja-print")
    }

    func testPrintAndSettings() {
        launch(["-pro"])
        tap("month.menu")
        tap("設定・バックアップ")
        XCTAssertTrue(element("settings.import").waitForExistence(timeout: 10))
        shot("flow-ja-settings")
    }

    func testReviewDemo() {
        launch(language: "en")
        XCTAssertTrue(element("month.today").waitForExistence(timeout: 15))
        sleep(2)
        tap("day.19")
        tap("editor.text")
        element("editor.text").typeText("Dentist 17:00")
        sleep(2)
        tap("editor.done")
        sleep(2)
        tap("month.scan")
        sleep(2)
        tap("scan.sample")
        XCTAssertTrue(element("review.add").waitForExistence(timeout: 90))
        sleep(3)
        tap("review.add")
        sleep(3)
        tap("month.compare")
        sleep(3)
        tap("month.compare")
        tap("month.week")
        sleep(3)
        tap("month.week")
        tap("month.menu")
        tap("Share & QR code")
        requireShareReady()
        sleep(3)
        tap("Done")
        tap("month.menu")
        tap("Settings & backup")
        XCTAssertTrue(element("settings.import").waitForExistence(timeout: 15))
        sleep(3)
        tap("Done")
        tap("month.next")  // a month other than the current one: comparison is locked
        tap("month.compare")
        tap("compare.unlock")
        XCTAssertTrue(element("paywall.close").waitForExistence(timeout: 15))
        sleep(4)
        tap("paywall.close")
    }
}
