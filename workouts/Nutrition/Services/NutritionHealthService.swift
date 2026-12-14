import HealthKit
import Observation

@MainActor @Observable
final class NutritionHealthService {
    private let store = HKHealthStore()
    private(set) var isSaving = false
    private(set) var pendingSample: HKSample?
    var errorMessage: String?

    private static let quantityTypes: [(HKQuantityTypeIdentifier, String)] = [
        (.dietaryEnergyConsumed, "Dietary Energy"), (.dietaryProtein, "Protein"),
        (.dietaryCarbohydrates, "Carbohydrates"), (.dietaryFatTotal, "Total Fat"),
        (.dietaryWater, "Water")
    ]

    func save(_ makeSample: () throws -> HKSample) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            guard HKHealthStore.isHealthDataAvailable() else { throw NutritionError.healthUnavailable }
            let sample = try pendingSample ?? makeSample()
            let components = (sample as? HKCorrelation)?.objects ?? [sample]
            let requiredTypes = Set(components.map(\.sampleType))
            try await store.requestAuthorization(toShare: requiredTypes, read: [])
            for (identifier, name) in Self.quantityTypes {
                let type = HKQuantityType(identifier)
                if requiredTypes.contains(type), store.authorizationStatus(for: type) != .sharingAuthorized {
                    throw NutritionError.healthPermission(name)
                }
            }
            // Reuse the exact sample if HealthKit returns an uncertain result.
            pendingSample = sample
            try await store.save(sample)
            pendingSample = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    static func makeSample(for entry: HydrationEntry) throws -> HKSample {
        let volume = try entry.validatedVolume()
        if entry.drink == .coffee {
            let title = entry.drink.rawValue
            let item = FoodItem(name: title, portion: "", hydrationMilliliters: volume)
            return try makeSample(for: NutritionEntry(id: entry.id, title: title, date: entry.date, items: [item]))
        }
        return HKQuantitySample(
            type: HKQuantityType(.dietaryWater),
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: volume),
            start: entry.date, end: entry.date,
            metadata: metadata(id: entry.id, title: entry.drink.rawValue)
        )
    }

    static func makeSample(for entry: NutritionEntry) throws -> HKCorrelation {
        try entry.validate()
        let metadata = metadata(id: entry.id, title: entry.title)
        let syncIdentifier = "workout.nutrition.\(entry.id.uuidString)"

        func quantity(_ type: HKQuantityTypeIdentifier, value: Double, unit: HKUnit, suffix: String) -> HKQuantitySample {
            var componentMetadata = metadata
            componentMetadata[HKMetadataKeySyncIdentifier] = syncIdentifier + "." + suffix
            return HKQuantitySample(
                type: HKQuantityType(type), quantity: HKQuantity(unit: unit, doubleValue: value),
                start: entry.date, end: entry.date, metadata: componentMetadata
            )
        }

        var samples: Set<HKSample> = []
        if let calories = entry.calories {
            samples.insert(quantity(.dietaryEnergyConsumed, value: calories, unit: .kilocalorie(), suffix: "energy"))
        }
        if let protein = entry.proteinGrams {
            samples.insert(quantity(.dietaryProtein, value: protein, unit: .gram(), suffix: "protein"))
        }
        if let carbs = entry.carbohydrateGrams {
            samples.insert(quantity(.dietaryCarbohydrates, value: carbs, unit: .gram(), suffix: "carbohydrates"))
        }
        if let fat = entry.fatGrams {
            samples.insert(quantity(.dietaryFatTotal, value: fat, unit: .gram(), suffix: "fat"))
        }
        if entry.hydrationMilliliters > 0 {
            samples.insert(quantity(.dietaryWater, value: entry.hydrationMilliliters,
                                    unit: .literUnit(with: .milli), suffix: "water"))
        }

        return HKCorrelation(type: HKCorrelationType(.food), start: entry.date, end: entry.date,
                             objects: samples, metadata: metadata)
    }

    private static func metadata(id: UUID, title: String) -> [String: Any] {
        [
            HKMetadataKeySyncIdentifier: "workout.nutrition.\(id.uuidString)",
            HKMetadataKeySyncVersion: 1,
            HKMetadataKeyWasUserEntered: true,
            HKMetadataKeyFoodType: title.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
    }
}
