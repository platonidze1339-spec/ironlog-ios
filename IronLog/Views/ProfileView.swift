import SwiftUI
import Charts

struct ProfileView: View {
    @Environment(DiaryStore.self) private var store
    @State private var importing = false
    @State private var exporting = false
    @State private var pendingImport: Data?
    @State private var weight = ""
    var body: some View {
        Form {
            Section("Профиль") {
                TextField("Имя", text: field("name"))
                TextField("Рост, см", text: field("height")).keyboardType(.decimalPad)
                TextField("Вес, кг", text: field("weight")).keyboardType(.decimalPad)
                TextField("Возраст", text: field("age")).keyboardType(.numberPad)
            }
            Section("Вес тела") {
                TextField("Сегодня, кг", text: $weight).keyboardType(.decimalPad)
                Button("Записать вес") {
                    guard let number = Double(weight.replacingOccurrences(of: ",", with: ".")), number > 0, number.isFinite else {
                        store.error = "Введите положительный вес."; return
                    }
                    var candidate = store.data
                    var entries = candidate["weightLog"].array.filter { $0["date"].text != JSONValue.today }
                    entries.append(.object(["date": .string(JSONValue.today), "weight": .number(number)]))
                    candidate["weightLog"] = .array(entries.sorted { $0["date"].text < $1["date"].text })
                    candidate["profile"]["weight"] = .number(number)
                    if store.commit(candidate) { weight = "" }
                }
                Chart(Array(store.data["weightLog"].array.enumerated()), id: \.offset) { _, entry in
                    LineMark(x: .value("Дата", entry["date"].text), y: .value("Вес", entry["weight"].number))
                }.frame(height: 160)
            }
            Section("Настройки") {
                Stepper("Отдых · \(Int(store.data["settings"]["defaultRestSeconds"].number)) с", value: Binding(get: { Int(store.data["settings"]["defaultRestSeconds"].number) }, set: { value in
                    var settings = store.data["settings"]; settings["defaultRestSeconds"] = .number(Double(value)); store.update("settings", settings)
                }), in: 15...600, step: 15)
            }
            Section("За всё время") {
                LabeledContent("Тренировок", value: String(store.data["history"].array.count))
                LabeledContent("Тоннаж, кг", value: store.data["history"].array.reduce(0) { $0 + WorkoutMath.tonnage($1["exercises"].array) }.formatted())
            }
            Section("Резервная копия") {
                Button("Экспорт JSON") { exporting = true }
                Button("Импорт JSON") { importing = true }
            }
        }.navigationTitle("Профиль")
        .fileExporter(isPresented: $exporting, document: BackupDocument(bytes: store.backup), contentType: .json, defaultFilename: "IronLog-\(JSONValue.today)") { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let bytes = try Data(contentsOf: url)
                _ = try DiaryStore.decode(bytes)
                pendingImport = bytes
            } catch { store.error = error.localizedDescription }
        }
        .confirmationDialog("Заменить дневник данными из копии?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
            Button("Восстановить", role: .destructive) {
                if let bytes = pendingImport { store.restore(bytes) }; pendingImport = nil
            }
        }
    }
    private func field(_ key: String) -> Binding<String> {
        Binding(get: { store.data["profile"][key].text }, set: { value in
            var profile = store.data["profile"]; profile[key] = .string(value); store.update("profile", profile)
        })
    }
}
