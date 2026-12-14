import Foundation
import HealthKit
import Testing
@testable import workouts

@MainActor
struct PhotoNutritionTests {
    @Test func reviewedDrinkIsOneNamedCorrelationWithStableComponentIdentifiers() throws {
        let entry = NutritionEntry(id: UUID(), title: "Coffee with milk", date: .now, items: [
            FoodItem(name: "Espresso", portion: "30 mL", calories: 3, proteinGrams: 0,
                     carbohydrateGrams: 0, fatGrams: 0, hydrationMilliliters: 30),
            FoodItem(name: "Milk", portion: "220 mL", calories: 130, proteinGrams: 7,
                     carbohydrateGrams: 10, fatGrams: 7, hydrationMilliliters: 220)
        ])
        let sample = try NutritionHealthService.makeSample(for: entry)
        let retry = try NutritionHealthService.makeSample(for: entry)

        #expect(sample.metadata?[HKMetadataKeyFoodType] as? String == "Coffee with milk")
        #expect(sample.startDate == entry.date)
        #expect(sample.objects.count == 5)
        #expect(sample.metadata?[HKMetadataKeySyncIdentifier] as? String == retry.metadata?[HKMetadataKeySyncIdentifier] as? String)

        let expectations: [(HKQuantityTypeIdentifier, HKUnit, Double)] = [
            (.dietaryEnergyConsumed, .kilocalorie(), 133),
            (.dietaryProtein, .gram(), 7), (.dietaryCarbohydrates, .gram(), 10), (.dietaryFatTotal, .gram(), 7),
            (.dietaryWater, .literUnit(with: .milli), 250)
        ]
        for (identifier, unit, amount) in expectations {
            let type = HKQuantityType(identifier)
            let component = try #require(sample.objects(for: type).first as? HKQuantitySample)
            let retryComponent = try #require(retry.objects(for: type).first)
            let componentID = try #require(component.metadata?[HKMetadataKeySyncIdentifier] as? String)
            #expect(component.quantity.doubleValue(for: unit) == amount)
            #expect(componentID == retryComponent.metadata?[HKMetadataKeySyncIdentifier] as? String)
        }
    }

    @Test func unknownMacrosAreOmittedAndZeroCalorieDrinksAreAccepted() throws {
        let entry = NutritionEntry(id: UUID(), title: "Iced tea", date: .now, items: [
            FoodItem(name: "Tea", portion: "300 mL", calories: 0, hydrationMilliliters: 300)
        ])
        let sample = try NutritionHealthService.makeSample(for: entry)
        #expect(sample.objects.count == 2)
        #expect(sample.objects(for: HKQuantityType(.dietaryWater)).count == 1)
        #expect(sample.objects(for: HKQuantityType(.dietaryProtein)).isEmpty)
    }

    @Test func incompleteMacroTotalsAndInvalidEstimatesAreHandled() throws {
        var entry = NutritionEntry(id: UUID(), title: "Lunch", date: .now, items: [
            FoodItem(name: "Beans", portion: "1 cup", calories: 220, proteinGrams: 15),
            FoodItem(name: "Bread", portion: "1 slice", calories: 90)
        ])
        let sample = try NutritionHealthService.makeSample(for: entry)
        #expect(sample.objects(for: HKQuantityType(.dietaryProtein)).isEmpty)

        entry.items[1].calories = .infinity
        #expect(throws: NutritionError.self) { try NutritionHealthService.makeSample(for: entry) }
    }
}
