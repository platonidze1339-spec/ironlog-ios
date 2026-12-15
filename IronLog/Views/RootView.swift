import SwiftUI
import Charts
import UniformTypeIdentifiers

@main
struct IronLogApp: App {
    @State private var store = DiaryStore()
    var body: some Scene {
        WindowGroup { RootView().environment(store) }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws { bytes = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: bytes) }
}

struct RootView: View {
    @Environment(DiaryStore.self) private var store
    var body: some View {
        @Bindable var store = store
        TabView {
            NavigationStack { TrainingView() }.tabItem { Label("Тренировка", systemImage: "dumbbell") }
            NavigationStack { HistoryView() }.tabItem { Label("История", systemImage: "calendar") }
            NavigationStack { ProgressView() }.tabItem { Label("Прогресс", systemImage: "chart.xyaxis.line") }
            NavigationStack { ProgramView() }.tabItem { Label("Программа", systemImage: "list.bullet") }
            NavigationStack { ProfileView() }.tabItem { Label("Профиль", systemImage: "person") }
        }
        .alert("IronLog", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("Закрыть") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

struct TrainingView: View {
    @Environment(DiaryStore.self) private var store
    @State private var timerEnd: Date?
    var body: some View {
        List {
            if store.draft == .null {
                if store.data["program"].array.isEmpty {
                    ContentUnavailableView("Выберите программу", systemImage: "dumbbell", description: Text("Готовые планы доступны во вкладке «Программа»."))
                }
                ForEach(Array(store.data["program"].array.enumerated()), id: \.offset) { _, day in
                    Button { store.start(day) } label: {
                        VStack(alignment: .leading) {
                            Text(day["title"].text).font(.headline)
                            Text(day["muscles"].text).font(.subheadline)
                        }
                    }
                }
            } else {
                Section("Тренировка · \(store.draft["date"].text)") {
                    ForEach(Array(store.draft["exercises"].array.enumerated()), id: \.offset) { index, exercise in
                        NavigationLink(exercise["name"].text) {
                            ExerciseEditor(exercise: exerciseBinding(index), onDone: startRest)
                        }
                    }
                }
                Section("Самочувствие") { RecoveryEditor(value: recoveryBinding) }
                Section {
                    Button("Начать отдых", action: startRest)
                    if let end = timerEnd, end > Date() {
                        Text(timerInterval: Date()...end, countsDown: true).font(.largeTitle.monospacedDigit())
                        Button("Остановить отдых") { timerEnd = nil; Task { await RestActivity.shared.stop() } }
                    }
                    Button("Сохранить тренировку") {
                        store.finish()
                        if store.draft == .null { timerEnd = nil; Task { await RestActivity.shared.stop() } }
                    }
                }
            }
        }.navigationTitle("Тренировка")
    }
    private var recoveryBinding: Binding<JSONValue> {
        Binding(get: { store.draft["recovery"] }, set: { value in
            var draft = store.draft; draft["recovery"] = value; store.saveDraft(draft)
        })
    }
    private func exerciseBinding(_ index: Int) -> Binding<JSONValue> {
        Binding(get: { store.draft["exercises"].array[index] }, set: { value in
            var draft = store.draft
            var exercises = draft["exercises"].array
            exercises[index] = value
            draft["exercises"] = .array(exercises)
            store.saveDraft(draft)
        })
    }
    private func startRest() {
        let end = Date().addingTimeInterval(max(1, store.data["settings"]["defaultRestSeconds"].number))
        timerEnd = end
        Task {
            do { try await RestActivity.shared.start(until: end) }
            catch { store.error = error.localizedDescription }
        }
    }
}

struct ExerciseEditor: View {
    @Binding var exercise: JSONValue
    var onDone: () -> Void = {}
    @State private var invalid = false
    var body: some View {
        Form {
            Section("Упражнение") {
                TextField("Название", text: textBinding("name"))
                TextField("Группа мышц", text: textBinding("muscle"))
                TextField("Заметка", text: textBinding("note"), axis: .vertical)
            }
            ForEach(Array(exercise["sets"].array.enumerated()), id: \.offset) { index, set in
                Section("Подход \(index + 1)") {
                    TextField("Вес, кг", text: setText(index, "weight")).keyboardType(.decimalPad)
                    TextField("Повторения", text: setText(index, "reps")).keyboardType(.numberPad)
                    TextField("RIR", text: setText(index, "rir")).keyboardType(.numberPad)
                    Toggle("Разминка", isOn: Binding(get: { set["isWarmup"].flag }, set: { updateSet(index, "isWarmup", .bool($0)) }))
                    Toggle("Выполнен", isOn: Binding(get: { set["done"].flag }, set: { done in
                        guard !done || WorkoutMath.validSet(exercise["sets"].array[index]) else { invalid = true; return }
                        updateSet(index, "done", .bool(done))
                        if done { onDone() }
                    }))
                    Button("Удалить подход", role: .destructive) {
                        var sets = exercise["sets"].array; sets.remove(at: index); exercise["sets"] = .array(sets)
                    }
                }
            }
            Button("Добавить подход") {
                exercise["sets"] = .array(exercise["sets"].array + [.object(["weight": .string(""), "reps": .string("")])])
            }
        }
        .navigationTitle(exercise["name"].text)
        .alert("Проверьте вес и повторения", isPresented: $invalid) { Button("Хорошо", role: .cancel) {} }
    }
    private func textBinding(_ key: String) -> Binding<String> {
        Binding(get: { exercise[key].text }, set: { exercise[key] = .string($0) })
    }
    private func setText(_ index: Int, _ key: String) -> Binding<String> {
        Binding(get: { exercise["sets"].array[index][key].text }, set: { updateSet(index, key, .string($0)) })
    }
    private func updateSet(_ index: Int, _ key: String, _ value: JSONValue) {
        var sets = exercise["sets"].array
        sets[index][key] = value
        exercise["sets"] = .array(sets)
    }
}

struct RecoveryEditor: View {
    @Binding var value: JSONValue
    private let fields = [("sleep", "Сон"), ("food", "Питание"), ("mood", "Самочувствие до"), ("stress", "Стресс"), ("energy", "Энергия"), ("after", "Самочувствие после")]
    var body: some View {
        ForEach(fields, id: \.0) { key, title in
            Picker(title, selection: Binding(get: { Int(value[key].number) }, set: { number in
                value[key] = number == 0 ? .null : .number(Double(number)); value["scale"] = .number(5)
            })) {
                Text("Не указано").tag(0)
                ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
            }
        }
    }
}

struct ProgramView: View {
    @Environment(DiaryStore.self) private var store
    @State private var selectedTemplate: JSONValue?
    var body: some View {
        List {
            Section("Моя программа") {
                ForEach(Array(store.data["program"].array.enumerated()), id: \.offset) { index, day in
                    NavigationLink(day["title"].text) { DayEditor(index: index) }
                }.onDelete { offsets in
                    var days = store.data["program"].array; days.remove(atOffsets: offsets); store.update("program", .array(days))
                }
                Button("Добавить день") {
                    let day: JSONValue = .object(["day": .id(), "title": .string("Новый день"), "exercises": .array([])])
                    store.update("program", .array(store.data["program"].array + [day]))
                }
            }
            Section("Готовые программы") {
                ForEach(Array(store.templates.enumerated()), id: \.offset) { _, template in
                    Button { selectedTemplate = template } label: {
                        VStack(alignment: .leading) {
                            Text(template["name"].text).font(.headline)
                            Text(template["description"].text).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.navigationTitle("Программа")
        .confirmationDialog("Заменить текущую программу?", isPresented: Binding(get: { selectedTemplate != nil }, set: { if !$0 { selectedTemplate = nil } })) {
            Button("Применить программу", role: .destructive) {
                if let template = selectedTemplate { store.update("program", template["days"]) }
                selectedTemplate = nil
            }
        }
    }
}

struct DayEditor: View {
    @Environment(DiaryStore.self) private var store
    let index: Int
    private var day: JSONValue { store.data["program"].array[index] }
    var body: some View {
        Form {
            TextField("Название дня", text: Binding(get: { day["title"].text }, set: { update("title", .string($0)) }))
            ForEach(Array(day["exercises"].array.enumerated()), id: \.offset) { exerciseIndex, exercise in
                Section {
                    TextField("Упражнение", text: exerciseText(exerciseIndex, "name"))
                    TextField("Группа мышц", text: exerciseText(exerciseIndex, "muscle"))
                    Stepper("Подходов · \(Int(exercise["defaultSets"].number))", value: Binding(get: { max(1, Int(exercise["defaultSets"].number)) }, set: { setExercise(exerciseIndex, "defaultSets", .number(Double($0))) }), in: 1...20)
                }
            }.onDelete { offsets in
                var exercises = day["exercises"].array; exercises.remove(atOffsets: offsets); update("exercises", .array(exercises))
            }.onMove { from, to in
                var exercises = day["exercises"].array; exercises.move(fromOffsets: from, toOffset: to); update("exercises", .array(exercises))
            }
            Button("Добавить упражнение") {
                update("exercises", .array(day["exercises"].array + [.object(["id": .id(), "name": .string("Новое упражнение"), "defaultSets": .number(3)])]))
            }
        }.navigationTitle(day["title"].text).toolbar { EditButton() }
    }
    private func update(_ key: String, _ value: JSONValue) {
        var days = store.data["program"].array; days[index][key] = value; store.update("program", .array(days))
    }
    private func exerciseText(_ exercise: Int, _ key: String) -> Binding<String> {
        Binding(get: { day["exercises"].array[exercise][key].text }, set: { setExercise(exercise, key, .string($0)) })
    }
    private func setExercise(_ index: Int, _ key: String, _ value: JSONValue) {
        var exercises = day["exercises"].array; exercises[index][key] = value; update("exercises", .array(exercises))
    }
}
