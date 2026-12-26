import SwiftUI
import TateKit

@main
struct TateApp: App {
    @State private var model: AppModel
    @State private var shop: Shop
    @Environment(\.scenePhase) private var phase
    @AppStorage("textSize") private var textSize = 0

    init() {
        let args = ProcessInfo.processInfo.arguments
        var today = Shared.today()
        if let i = args.firstIndex(of: "-today"), i + 1 < args.count, let day = Day(args[i + 1]) { today = day }
        var folder = Shared.folder
        if args.contains("-demo") {
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo", isDirectory: true)
            try? FileManager.default.removeItem(at: folder)
            Demo.write(to: folder, today: today)
            UserDefaults.standard.set(0, forKey: "scans")
            UserDefaults.standard.set(10, forKey: "imports")
        }
        _model = State(initialValue: AppModel(folder: folder, today: today))
        _shop = State(initialValue: Shop())
    }

    var body: some Scene {
        WindowGroup {
            MonthView()
                .dynamicTypeSize(textSize == 2 ? DynamicTypeSize.xxxLarge... : textSize == 1 ? DynamicTypeSize.xLarge... : DynamicTypeSize.xSmall...)
                .environment(model)
                .environment(shop)
                .tint(Palette.blue)
                .preferredColorScheme(.light)
                .onOpenURL { model.open($0) }
                .onChange(of: phase) { _, new in
                    guard new == .active else { return }
                    model.refreshToday()
                    model.scheduleReminders()
                }
        }
    }
}
