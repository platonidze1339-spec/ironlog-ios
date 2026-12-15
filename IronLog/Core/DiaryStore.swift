import Foundation
import Observation

@MainActor @Observable
final class DiaryStore {
    private(set) var data: JSONValue = .object([
        "version": .number(2), "program": .array([]), "history": .array([]),
        "drafts": .object([:]), "profile": .object([:]), "weightLog": .array([]),
        "settings": .object(["defaultRestSeconds": .number(90)]), "edit": .null
    ])
    var error: String?
    private(set) var recoveryRequired = false
    private let file: URL
    let templates: [JSONValue]

    init() {
        file = URL.applicationSupportDirectory.appendingPathComponent("IronLog/diary.json")
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                data = try Self.decode(Data(contentsOf: file))
            }
        } catch { recoveryRequired = true; self.error = error.localizedDescription }
        do {
            guard let url = Bundle.main.url(forResource: "templates", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            templates = try JSONDecoder().decode([JSONValue].self, from: Data(contentsOf: url))
        } catch { templates = []; self.error = error.localizedDescription }
    }

    static func decode(_ bytes: Data) throws -> JSONValue {
        let value = try JSONDecoder().decode(JSONValue.self, from: bytes)
        guard case .array = value["program"], case .array = value["history"],
              !value["partial"].flag,
              value["version"] == .null || value["version"].number == 2 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for day in value["program"].array {
            guard case .array = day["exercises"] else { throw CocoaError(.fileReadCorruptFile) }
        }
        for workout in value["history"].array {
            guard case .array = workout["exercises"] else { throw CocoaError(.fileReadCorruptFile) }
            for exercise in workout["exercises"].array {
                guard case .array = exercise["sets"] else { throw CocoaError(.fileReadCorruptFile) }
            }
        }
        return value
    }

    @discardableResult
    func commit(_ candidate: JSONValue) -> Bool {
        guard !recoveryRequired else { error = "Сначала восстановите данные из резервной копии."; return false }
        do {
            let bytes = try JSONEncoder().encode(candidate)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: file, options: [.atomic])
            data = candidate
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    func update(_ key: String, _ value: JSONValue) {
        var candidate = data
        candidate[key] = value
        commit(candidate)
    }
    func restore(_ bytes: Data) {
        do {
            var candidate = try Self.decode(bytes)
            candidate["version"] = .number(2)
            let wasBlocked = recoveryRequired
            recoveryRequired = false
            if !commit(candidate) { recoveryRequired = wasBlocked }
        } catch { self.error = error.localizedDescription }
    }
    var backup: Data {
        var value = data
        value["exportedAt"] = .string(ISO8601DateFormatter().string(from: Date()))
        return (try? JSONEncoder().encode(value)) ?? Data()
    }
    func start(_ day: JSONValue) {
        var candidate = data
        let key = day["day"].text
        candidate["activeDay"] = day["day"]
        if candidate["drafts"][key] == .null {
            let exercises = day["exercises"].array.map { exercise -> JSONValue in
                var result = exercise
                result["exId"] = exercise["id"]
                result["sets"] = .array((0..<max(1, Int(exercise["defaultSets"].number))).map { _ in
                    .object(["weight": .string(""), "reps": .string(""), "rir": .string(""), "done": .bool(false)])
                })
                return result
            }
            candidate["drafts"][key] = .object([
                "exercises": .array(exercises), "date": .string(JSONValue.today),
                "startedAt": .number(Date().timeIntervalSince1970 * 1000)
            ])
        }
        commit(candidate)
    }
    var activeKey: String { data["activeDay"].text }
    var draft: JSONValue { data["drafts"][activeKey] }
    func saveDraft(_ draft: JSONValue) {
        var candidate = data
        candidate["drafts"][activeKey] = draft
        commit(candidate)
    }
    func finish() {
        let exercises = draft["exercises"].array
        guard exercises.flatMap({ $0["sets"].array }).contains(where: { !$0["isWarmup"].flag && WorkoutMath.validSet($0) }) else { error = "Заполните хотя бы один рабочий подход."; return }
        var workout = draft
        workout["id"] = .id()
        workout["createdAt"] = .number(Date().timeIntervalSince1970 * 1000)
        workout["day"] = data["activeDay"]
        workout["dayTitle"] = data["program"].array.first { $0["day"].text == activeKey }?["title"] ?? .string("Тренировка")
        workout["durationSec"] = .number(max(0, Date().timeIntervalSince1970 - draft["startedAt"].number / 1000))
        var candidate = data
        candidate["history"] = .array(data["history"].array + [workout])
        var drafts = candidate["drafts"].object
        drafts.removeValue(forKey: activeKey)
        candidate["drafts"] = .object(drafts)
        candidate["activeDay"] = .null
        commit(candidate)
    }
}
