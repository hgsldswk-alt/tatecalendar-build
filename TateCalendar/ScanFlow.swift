import SwiftUI
import PhotosUI
import VisionKit
import AVFoundation
import TateKit

struct ScanFlow: View {
    let finished: (Int) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var result: ScanResult?
    @State private var failed = false
    @State private var camera = false
    @State private var item: PhotosPickerItem?
    @Environment(\.openURL) private var openURL

    private var denied: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status == .denied || status == .restricted
    }

    var body: some View {
        NavigationStack {
            Group {
                if let result {
                    ReviewView(result: result, retake: reset) { entries in
                        let count = model.add(entries)
                        shop.scans += 1
                        finished(count)
                        dismiss()
                    }
                } else if let image {
                    ReadingView(image: image)
                } else {
                    start
                }
            }
            .background(Palette.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }.accessibilityIdentifier("scan.close")
                }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            DocumentCamera { shot in
                camera = false
                if let shot { read(shot, flatten: false) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self), let photo = UIImage(data: data) {
                    read(photo, flatten: true)
                } else {
                    failed = true
                }
                item = nil
            }
        }
    }

    private var start: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(failed ? "noTable" : denied ? "camera" : "sampleSchedule")
                    .resizable().scaledToFit()
                    .frame(height: 190)
                    .overlay { if !failed && !denied { ScanCorners() } }
                    .padding(.top, 8)
                if denied && !failed {
                    Text("カメラが使えません").font(.title3.bold())
                    Text("設定でカメラを許可するか、写真から選んでください。")
                        .font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                    Button("設定を開く") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } else if failed {
                    Text("表が見つかりません").font(.title3.bold())
                    Text("紙を平らに置いて、明るい場所で真上から撮ってください。日付が縦に並んだ月の予定表が読めます。")
                        .font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                        .accessibilityIdentifier("scan.failed")
                } else {
                    Text("学校の行事予定表を読み取る").font(.title3.bold())
                    Text("日・曜・行事が並んだ月の予定表を撮ると、1か月分がまとめて入ります。写真は端末の外に送りません。")
                        .font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
                }
                if VNDocumentCameraViewController.isSupported && !denied {
                    Button { camera = true } label: { Label("カメラで撮る", systemImage: "camera.fill").bigButton(filled: true) }
                        .accessibilityIdentifier("scan.camera")
                }
                PhotosPicker(selection: $item, matching: .images) {
                    Label("写真から選ぶ", systemImage: "photo").bigButton(filled: denied || !VNDocumentCameraViewController.isSupported)
                }
                Button {
                    if let sample = UIImage(named: "sampleSchedule") { read(sample, flatten: false) }
                } label: {
                    Text("サンプルの予定表で試す").font(.subheadline)
                }
                .accessibilityIdentifier("scan.sample")
                if !shop.isPro {
                    Text("無料版の読み取りは1回まで").font(.caption).foregroundStyle(Palette.soft)
                }
            }
            .padding(24)
        }
    }

    private func reset() {
        result = nil
        image = nil
    }

    private func read(_ photo: UIImage, flatten: Bool) {
        failed = false
        image = photo
        Task {
            let found = try? await Scanner.read(photo, flatten: flatten, today: model.today)
            if let found, found.rows.contains(where: { !$0.text.isEmpty }) {
                withAnimation { result = found }
            } else {
                image = nil
                failed = true
            }
        }
    }
}

struct ScanCorners: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width, h = geo.size.height, l = 26.0
                for (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0, -1, 1), (0, h, 1, -1), (w, h, -1, -1)] {
                    path.move(to: CGPoint(x: x + dx * l, y: y))
                    path.addLine(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x, y: y + dy * l))
                }
            }
            .stroke(Palette.sun, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
        .padding(-8)
    }
}

struct ReadingView: View {
    let image: UIImage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var down = false

    var body: some View {
        VStack(spacing: 18) {
            Image(uiImage: image)
                .resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    GeometryReader { geo in
                        if !reduceMotion {
                            Capsule().fill(Palette.sun)
                                .frame(width: geo.size.width + 16, height: 8)
                                .shadow(color: Palette.sun, radius: 8)
                                .offset(x: -8, y: down ? geo.size.height - 8 : 0)
                        }
                    }
                }
                .padding(24)
            ProgressView()
            Text("読み取り中…").font(.headline)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { down = true }
        }
    }
}

struct ReviewRow: Identifiable {
    let id = UUID()
    let day: Int
    var text: String
    var unsure: Bool
    var keep = true
}

struct ReviewView: View {
    let result: ScanResult
    let retake: () -> Void
    let add: ([Entry]) -> Void
    @Environment(AppModel.self) private var model
    @State private var year = 2026
    @State private var month = 1
    @State private var rows: [ReviewRow] = []
    @State private var remind = false
    @State private var blocked = false
    @Environment(\.openURL) private var openURL

    private var chosen: [ReviewRow] {
        rows.filter { $0.keep && !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.day <= Day.length(year: year, month: month) }
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    Text("黄色の行は確認してください。文字はそのまま直せます。")
                        .font(.footnote).foregroundStyle(Palette.soft)
                    Stepper(value: $year, in: 2000...2100) { Text(verbatim: "\(year)") }
                    Picker("月", selection: $month) {
                        ForEach(1...12, id: \.self) { Text(MonthTitle.big(year, $0)).tag($0) }
                    }
                    .accessibilityIdentifier("review.month")
                    Toggle("前の日の夜に知らせる", isOn: $remind)
                        .onChange(of: remind) { _, on in if on { Task { blocked = !(await Reminders.ask()) } } }
                    if blocked {
                        Button("通知がオフです。設定アプリで許可してください。") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .font(.footnote)
                    }
                }
                Section {
                    ForEach($rows) { $row in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Button { row.keep.toggle() } label: {
                                Image(systemName: row.keep ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(Palette.blue)
                            }
                            .buttonStyle(.plain)
                            Text(label(row.day)).font(.subheadline.bold()).frame(width: 62, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                TextField("予定", text: $row.text, axis: .vertical)
                                    .onChange(of: row.text) { _, _ in row.unsure = false }
                                if row.unsure {
                                    Text("確認してください").font(.caption2.bold()).foregroundStyle(Color(hex: "9A6A00"))
                                }
                            }
                        }
                        .opacity(row.keep ? 1 : 0.45)
                        .listRowBackground(row.unsure ? Color(hex: "FFF0B8") : Color.white)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            Button {
                add(chosen.map { Entry(day: Day(year, month, $0.day), text: $0.text.trimmingCharacters(in: .whitespaces), tag: "school", remind: remind ? true : nil) })
            } label: {
                Text("\(chosen.count)件をカレンダーに追加").bigButton(filled: true)
            }
            .disabled(chosen.isEmpty)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .accessibilityIdentifier("review.add")
        }
        .navigationTitle(Text("\(chosen.count)件を読み取りました"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("撮り直す", action: retake) }
        }
        .onAppear {
            guard rows.isEmpty else { return }
            let m = result.month ?? model.month
            month = m
            year = result.year ?? (result.month == nil ? model.year : guessYear(m))
            rows = result.rows.filter { !$0.text.isEmpty }.map { ReviewRow(day: $0.day, text: $0.text, unsure: $0.unsure) }
        }
    }

    private func guessYear(_ m: Int) -> Int {
        let t = model.today
        let gap = m - t.month
        return gap > 6 ? t.year - 1 : gap < -6 ? t.year + 1 : t.year
    }

    private func label(_ day: Int) -> String {
        guard day <= Day.length(year: year, month: month) else { return "\(day)" }
        let d = Day(year, month, day)
        return "\(day)(\(d.weekdayName))"
    }
}

extension View {
    func bigButton(filled: Bool) -> some View {
        font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(filled ? Palette.blue : Color.white, in: Capsule())
            .foregroundStyle(filled ? .white : Palette.blue)
            .overlay(Capsule().stroke(Palette.blue, lineWidth: filled ? 0 : 1.5))
    }
}
