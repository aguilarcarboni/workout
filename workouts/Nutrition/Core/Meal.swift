import Foundation

struct FoodItem: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var portion: String
    var calories: Double?
    var proteinGrams: Double?
    var carbohydrateGrams: Double?
    var fatGrams: Double?
    var hydrationMilliliters: Double?
}

struct MealEstimate {
    var title: String
    var items: [FoodItem]
    var assumptions: String
}

struct NutritionEntry {
    let id: UUID
    var title: String
    let date: Date
    var items: [FoodItem]

    var calories: Double? { total(\.calories) }
    var proteinGrams: Double? { total(\.proteinGrams) }
    var carbohydrateGrams: Double? { total(\.carbohydrateGrams) }
    var fatGrams: Double? { total(\.fatGrams) }
    var hydrationMilliliters: Double { items.reduce(0) { $0 + ($1.hydrationMilliliters ?? 0) } }

    private func total(_ keyPath: KeyPath<FoodItem, Double?>) -> Double? {
        guard !items.isEmpty, items.allSatisfy({ $0[keyPath: keyPath] != nil }) else { return nil }
        return items.reduce(0) { $0 + ($1[keyPath: keyPath] ?? 0) }
    }

    func validate(now: Date = .now) throws {
        try validateLoggedDate(date, now: now)
        let hasNutrition = [calories, proteinGrams, carbohydrateGrams, fatGrams].contains { ($0 ?? 0) > 0 }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !items.isEmpty, items.count <= 30,
              items.allSatisfy({ item in
                  !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  (item.calories.map { (0...10_000).contains($0) } ?? true) &&
                  [item.proteinGrams, item.carbohydrateGrams, item.fatGrams, item.hydrationMilliliters]
                      .allSatisfy { value in value.map { (0...5_000).contains($0) } ?? true }
              }),
              items.reduce(0, { $0 + ($1.calories ?? 0) }) <= 30_000, hydrationMilliliters <= 5_000,
              hasNutrition || hydrationMilliliters > 0 else {
            throw NutritionError.invalidMeal
        }
    }
}

enum HydrationDrink: String {
    case water = "Water"
    case coffee = "Coffee"
}

struct HydrationEntry {
    let id: UUID
    let drink: HydrationDrink
    let date: Date
    let milliliters: Double?

    func validatedVolume(now: Date = .now) throws -> Double {
        try validateLoggedDate(date, now: now)
        guard let milliliters, (1...5_000).contains(milliliters) else {
            throw NutritionError.invalidVolume
        }
        return milliliters
    }
}

private func validateLoggedDate(_ date: Date, now: Date) throws {
    guard date.timeIntervalSince1970.isFinite, date <= now.addingTimeInterval(60) else {
        throw NutritionError.invalidDate
    }
}

enum NutritionError: LocalizedError {
    case invalidMeal, invalidDate, invalidVolume, noFood, healthUnavailable
    case healthPermission(String), modelUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .invalidMeal: "Enter a food or drink name and a nutrition amount or drink volume."
        case .invalidDate: "Choose a time that has already passed."
        case .invalidVolume: "Enter a drink volume from 1 to 5,000 mL."
        case .noFood: "No food or drink was identified. Try a clearer photo or add a note about what it shows."
        case .healthUnavailable: "Apple Health isn’t available on this device."
        case .healthPermission(let type): "Allow Workout to write \(type) in Settings → Health → Data Access & Devices → Workout."
        case .modelUnavailable(let reason): reason
        }
    }
}
