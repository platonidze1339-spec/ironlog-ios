import SwiftUI
import Charts

struct HistoryView: View {
    @Environment(DiaryStore.self) private var store
    @State private var search = ""
    private var entries: [(offset: Int, element: JSONValue)] {
        Array(store.data["history"].array.enumerated()).reversed().filter {
            search.isEmpty || $0.element["date"].text.contains(search) || $0.element["dayTitle"].text.localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        List {
            NavigationLink("Календарь") { CalendarView() }
            ForEach(entries, id: \.offset) { index, workout in
                NavigationLink {
                    WorkoutHistoryEditor(index: index)
                } label: {
                    VStack(alignment: .leading) {
                        Text(workout["dayTitle"].text).font(.headline)
                        Text(workout["date"].text)
                        Text("\(WorkoutMath.workingSets(workout["exercises"].array).count) подходов · \(WorkoutMath.tonnage(workout["exercises"].array), specifier: "%.0f") кг")
                            .foregroundStyle(.secondary)
                    }
                }
            }.onDelete { offsets in
                let original = Set(offsets.map { entries[$0].offset })
                let remaining = store.data["history"].array.enumerated().filter { !original.contains($0.offset) }.map(\.element)
                store.update("history", .array(remaining))
            }
        }.navigationTitle("История").searchable(text: $search, prompt: "Дата или название")
    }
}

struct WorkoutHistoryEditor: View {
    @Environment(DiaryStore.self) private var store
    let index: Int
    private var workout: JSONValue { store.data["history"].array[index] }
    var body: some View {
        List {
            Text(workout["date"].text)
            ForEach(Array(workout["exercises"].array.enumerated()), id: \.offset) { exerciseIndex, exercise in
                NavigationLink(exercise["name"].text) {
                    ExerciseEditor(exercise: Binding(get: { workout["exercises"].array[exerciseIndex] }, set: { value in
                        var exercises = workout["exercises"].array
                        exercises[exerciseIndex] = value
                        update("exercises", .array(exercises))
                    }))
                }
            }
            Section("Самочувствие") {
                RecoveryEditor(value: Binding(get: { workout["recovery"] }, set: { update("recovery", $0) }))
            }
        }.navigationTitle(workout["dayTitle"].text)
    }
    private func update(_ key: String, _ value: JSONValue) {
        var history = store.data["history"].array
        history[index][key] = value
        store.update("history", .array(history))
    }
}

struct ProgressView: View {
    @Environment(DiaryStore.self) private var store
    @State private var selected = ""
    @State private var metric = "weight"
    private var names: [String] {
        Set(store.data["history"].array.flatMap { $0["exercises"].array.map { $0["name"].text } }).sorted()
    }
    private var points: [(date: String, value: Double)] {
        store.data["history"].array.compactMap { workout in
            let exercises = workout["exercises"].array.filter { $0["name"].text == selected }
            let sets = WorkoutMath.workingSets(exercises)
            guard !sets.isEmpty else { return nil }
            let value: Double
            switch metric {
            case "volume": value = WorkoutMath.tonnage(exercises)
            case "reps": value = sets.map { $0["reps"].number }.max() ?? 0
            case "1rm": value = sets.map(WorkoutMath.oneRepMax).max() ?? 0
            default: value = sets.map { $0["weight"].number }.max() ?? 0
            }
            return (workout["date"].text, value)
        }.sorted { $0.date < $1.date }
    }
    var body: some View {
        List {
            Picker("Упражнение", selection: $selected) {
                Text("Выберите").tag("")
                ForEach(names, id: \.self) { Text($0).tag($0) }
            }
            Picker("Показатель", selection: $metric) {
                Text("Вес").tag("weight")
                Text("Повторы").tag("reps")
                Text("Объём").tag("volume")
                Text("1ПМ").tag("1rm")
            }
            Chart(Array(points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("Дата", point.date), y: .value("Результат", point.value))
                PointMark(x: .value("Дата", point.date), y: .value("Результат", point.value))
            }.frame(height: 230)
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                LabeledContent(point.date, value: point.value.formatted())
            }
            NavigationLink("Объём по мышцам") { VolumeView() }
            NavigationLink("Восстановление") { RecoveryView() }
        }.navigationTitle("Прогресс")
    }
}

struct VolumeView: View {
    @Environment(DiaryStore.self) private var store
    @State private var week = Date()
    private var volume: [(String, Int)] {
        let calendar = Calendar(identifier: .iso8601)
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: week) else { return [] }
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
        var result: [String: Int] = [:]
        for workout in store.data["history"].array {
            guard let date = formatter.date(from: workout["date"].text), date >= interval.start, date < interval.end else { continue }
            for exercise in workout["exercises"].array {
                result[exercise["muscle"].text, default: 0] += WorkoutMath.workingSets([exercise]).count
            }
        }
        return result.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
    var body: some View {
        List {
            DatePicker("Неделя", selection: $week, displayedComponents: .date)
            Chart(volume, id: \.0) { group, count in
                BarMark(x: .value("Подходы", count), y: .value("Мышцы", group))
            }.frame(height: 280)
            ForEach(volume, id: \.0) { group, count in LabeledContent(group, value: String(count)) }
        }.navigationTitle("Объём")
    }
}
