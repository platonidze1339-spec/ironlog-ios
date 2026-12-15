import Foundation

enum WorkoutMath {
    static func validSet(_ set: JSONValue) -> Bool {
        let reps = set["reps"].text.trimmingCharacters(in: .whitespacesAndNewlines)
        let weight = set["weight"].text.trimmingCharacters(in: .whitespacesAndNewlines)
        return reps.range(of: #"^\d+$"#, options: .regularExpression) != nil
            && set["reps"].number >= 1 && set["reps"].number <= 9_007_199_254_740_991
            && (weight.isEmpty || weight.range(of: #"^\d+(?:[.,]\d+)?$"#, options: .regularExpression) != nil)
            && set["weight"].number.isFinite
    }
    static func hasData(_ set: JSONValue) -> Bool {
        !set["weight"].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !set["reps"].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    static func workingSets(_ exercises: [JSONValue]) -> [JSONValue] {
        let sets = exercises.flatMap { $0["sets"].array }
        let usesChecks = sets.contains { $0["done"].flag && !$0["isWarmup"].flag && hasData($0) }
        return sets.filter { !$0["isWarmup"].flag && hasData($0) && (!usesChecks || $0["done"].flag) }
    }
    static func tonnage(_ exercises: [JSONValue]) -> Double {
        workingSets(exercises).reduce(0) { $0 + $1["weight"].number * $1["reps"].number }
    }
    static func oneRepMax(_ set: JSONValue) -> Double {
        let weight = set["weight"].number
        guard weight > 0, set["reps"].number > 0 else { return 0 }
        return set["reps"].number == 1 ? weight : (weight * (1 + set["reps"].number / 30) * 10).rounded() / 10
    }
}
