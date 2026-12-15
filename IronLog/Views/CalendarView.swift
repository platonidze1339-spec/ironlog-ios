import SwiftUI

struct CalendarView: View {
    @Environment(DiaryStore.self) private var store
    @State private var date = Date()
    private var key: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
    var body: some View {
        List {
            DatePicker("Дата", selection: $date, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
            let workouts = store.data["history"].array.filter { $0["date"].text == key }
            if workouts.isEmpty {
                Picker("Причина отсутствия", selection: Binding(get: { store.data["settings"]["absences"][key].text }, set: { value in
                    var settings = store.data["settings"]
                    settings["absences"][key] = value.isEmpty ? .null : .string(value)
                    store.update("settings", settings)
                })) {
                    Text("Не указано").tag("")
                    Text("Отдых").tag("rest")
                    Text("Пропуск").tag("skip")
                    Text("Болезнь").tag("ill")
                }
            }
            ForEach(Array(workouts.enumerated()), id: \.offset) { _, workout in
                LabeledContent(workout["dayTitle"].text, value: "\(WorkoutMath.workingSets(workout["exercises"].array).count) подходов")
            }
        }.navigationTitle("Календарь")
    }
}

struct RecoveryView: View {
    @Environment(DiaryStore.self) private var store
    var body: some View {
        List {
            ForEach(Array(store.data["history"].array.enumerated().reversed()), id: \.offset) { _, workout in
                Section(workout["date"].text) {
                    ForEach([("sleep", "Сон"), ("food", "Питание"), ("mood", "Самочувствие до"), ("stress", "Стресс"), ("energy", "Энергия"), ("after", "Самочувствие после")], id: \.0) { key, title in
                        if workout["recovery"][key] != .null {
                            LabeledContent(title, value: workout["recovery"][key].text)
                        }
                    }
                }
            }
        }.navigationTitle("Восстановление")
    }
}
