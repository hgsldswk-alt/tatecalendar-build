import SwiftUI
import TateKit

struct DayEditor: View {
    let day: Day
    @Environment(AppModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var text = ""
    @State private var note = ""
    @State private var tag = "school"
    @State private var remind = false
    @State private var repeats = 0
    @State private var blocked = false
    @State private var addingTag = false
    @State private var repeatingDelete: Entry?
    @State private var moving: Entry?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.book.entries(on: day)) { entry in
                        EntryRow(entry: entry, askToNotify: ask) { moving = entry }
                    }
                    .onDelete { offsets in
                        let list = model.book.entries(on: day)
                        for i in offsets {
                            if list[i].series != nil { repeatingDelete = list[i] } else { model.delete(list[i].id) }
                        }
                    }
                }
                Section("新しい予定") {
                    TextField("例：授業参観、歯医者 17:00", text: $text)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(add)
                        .accessibilityIdentifier("editor.text")
                    if text.isEmpty && !model.recent.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(model.recent) { old in
                                    Button {
                                        text = old.text
                                        note = old.note ?? ""
                                        tag = old.tag ?? "school"
                                    } label: { Chip(entry: Entry(day: day, text: old.text, tag: old.tag)) }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .accessibilityIdentifier("editor.recent")
                    }
                    TextField("持ち物・メモ（例：水筒、タオル）", text: $note)
                        .submitLabel(.done)
                        .accessibilityIdentifier("editor.note")
                    KitPicker(note: $note)
                    TagPicker(selection: $tag) {
                        if shop.isPro || (model.book.tags ?? []).filter { $0.shared != true }.count < Shop.freeTags {
                            addingTag = true
                        } else {
                            dismiss()
                            model.paywall = true
                        }
                    }
                    Toggle("前の日の夜に知らせる", isOn: $remind)
                        .onChange(of: remind) { _, on in if on { ask() } }
                        .accessibilityIdentifier("editor.remind")
                    Picker("くり返し", selection: $repeats) {
                        Text("しない").tag(0)
                        Text("毎週（3か月）").tag(1)
                        Text("毎週（3月末まで）").tag(2)
                    }
                    if blocked {
                        Button("通知がオフです。設定アプリで許可してください。") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .font(.footnote)
                    }
                    Button("追加", action: add)
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("editor.add")
                }
            }
            .navigationTitle(Text(day.date, format: .dateTime.month().day().weekday()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { add(); dismiss() }
                        .accessibilityIdentifier("editor.done")
                }
            }
            .sheet(isPresented: $addingTag) { TagEditor { tag = $0 } }
            .confirmationDialog("くり返しの予定です",
                                isPresented: Binding(get: { repeatingDelete != nil }, set: { if !$0 { repeatingDelete = nil } }),
                                titleVisibility: .visible, presenting: repeatingDelete) { entry in
                Button("この日だけ削除", role: .destructive) { model.delete(entry.id) }
                Button("この日以降をすべて削除", role: .destructive) {
                    if let series = entry.series { model.delete(series: series, from: entry.day) }
                }
            }
            .sheet(item: $moving) { MoveSheet(entry: $0) }
            .onAppear { focused = model.book.entries(on: day).isEmpty }
        }
    }

    private func add() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let items = String(note.trimmingCharacters(in: .whitespaces).prefix(200))
        let end: Day? = repeats == 1 ? day.adding(7 * 12) : repeats == 2 ? day.schoolYearEnd : nil
        model.add(Entry(day: day, text: String(trimmed.prefix(200)), tag: tag,
                        note: items.isEmpty ? nil : items, remind: remind ? true : nil), weeklyUntil: end)
        text = ""
        note = ""
        remind = false
        repeats = 0
    }

    private func ask() {
        Task { blocked = !(await Reminders.ask()) }
    }
}

struct MoveSheet: View {
    let entry: Entry
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            DatePicker("日付", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle(Text(entry.text))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("移す") {
                            model.move(entry.id, to: Day(date))
                            dismiss()
                        }
                        .accessibilityIdentifier("move.done")
                    }
                }
        }
        .onAppear { date = entry.day.date }
        .presentationDetents([.large])
    }
}

struct EntryRow: View {
    let entry: Entry
    let askToNotify: () -> Void
    let move: () -> Void
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var note = ""

    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: model.book.tag(entry.tag).symbol)
                .foregroundStyle(Palette.blue)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                TextField("予定", text: $text)
                    .submitLabel(.done)
                    .onSubmit { commit(remind: entry.remind) }
                TextField("持ち物・メモ", text: $note)
                    .font(.footnote)
                    .foregroundStyle(Palette.soft)
                    .submitLabel(.done)
                    .onSubmit { commit(remind: entry.remind) }
            }
            Button {
                let on = entry.remind != true
                commit(remind: on ? true : nil)
                if on { askToNotify() }
            } label: {
                Image(systemName: entry.remind == true ? "bell.fill" : "bell")
                    .foregroundStyle(Palette.blue)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("前の日の夜に知らせる")
            Button(action: move) {
                Image(systemName: "calendar.badge.clock").foregroundStyle(Palette.blue)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("日付を変える")
            .accessibilityIdentifier("entry.move")
        }
        .onAppear {
            text = entry.text
            note = entry.note ?? ""
        }
        .onDisappear { commit(remind: entry.remind) }
    }

    private func commit(remind: Bool?) {
        let items = note.isEmpty ? nil : String(note.prefix(200))
        guard text != entry.text || items != entry.note || remind != entry.remind,
              var changed = model.book.entries.first(where: { $0.id == entry.id }) else { return }
        changed.text = text
        changed.note = items
        changed.remind = remind
        model.update(changed)
    }
}

struct KitPicker: View {
    @Binding var note: String
    @Environment(AppModel.self) private var model
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.book.kits ?? []) { kit in
                    Button { note = kit.items } label: {
                        Label(kit.name, systemImage: "bag.fill")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Palette.sun.opacity(0.4), in: Capsule())
                            .foregroundStyle(Palette.ink)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    name = ""
                    naming = true
                } label: {
                    Label("持ち物セットに保存", systemImage: "plus")
                        .font(.footnote)
                }
                .buttonStyle(.plain)
                .foregroundStyle(note.isEmpty ? Palette.soft : Palette.blue)
                .disabled(note.isEmpty)
                .accessibilityIdentifier("kit.save")
            }
        }
        .alert("セットの名前", isPresented: $naming) {
            TextField("例：プール", text: $name)
            Button("保存") {
                let title = String(name.trimmingCharacters(in: .whitespaces).prefix(20))
                if !title.isEmpty { model.addKit(Kit(name: title, items: String(note.prefix(200)))) }
            }
            Button("キャンセル", role: .cancel) {}
        }
    }
}

struct TagPicker: View {
    @Binding var selection: String
    let add: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.book.allTags.filter { $0.id != Tag.imported.id }) { tag in
                    Button { selection = tag.id } label: {
                        Label(tag.name, systemImage: tag.symbol)
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(hex: tag.color), in: Capsule())
                            .overlay(Capsule().stroke(Palette.blue, lineWidth: selection == tag.id ? 2 : 0))
                            .foregroundStyle(Palette.ink)
                    }
                    .buttonStyle(.plain)
                }
                Button(action: add) {
                    Label("マークを作る", systemImage: "plus")
                        .font(.footnote)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.blue)
                .accessibilityIdentifier("tag.new")
            }
        }
    }
}

struct TagEditor: View {
    let created: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = "F9D6CD"
    @State private var symbol = "figure.run"

    static let colors = ["CFDFF7", "F9D6CD", "F6D365", "C3E3C6", "E3D4F4", "F7C8DC", "CDEDF0", "FFD8A8"]
    static let symbols = ["figure.run", "fork.knife", "soccerball", "baseball.fill", "paintbrush.fill", "book.fill",
                          "bus.fill", "gift.fill", "star.fill", "heart.fill", "pawprint.fill", "leaf.fill",
                          "music.mic", "camera.fill", "house.fill", "cart.fill", "airplane", "flag.fill"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("名前（例：運動会、給食当番）", text: $name)
                Section("色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
                        ForEach(TagEditor.colors, id: \.self) { c in
                            Circle().fill(Color(hex: c)).frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Palette.blue, lineWidth: color == c ? 3 : 0))
                                .onTapGesture { color = c }
                        }
                    }
                }
                Section("アイコン") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 14) {
                        ForEach(TagEditor.symbols, id: \.self) { s in
                            Image(systemName: s).font(.title3)
                                .frame(width: 40, height: 40)
                                .background(symbol == s ? Color(hex: color) : .clear, in: Circle())
                                .onTapGesture { symbol = s }
                        }
                    }
                }
            }
            .navigationTitle("マークを作る")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let tag = Tag(name: String(name.trimmingCharacters(in: .whitespaces).prefix(12)), color: color, symbol: symbol)
                        model.addTag(tag)
                        created(tag.id)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
