import Foundation
import HealthKit
import Testing
@testable import workouts

@MainActor
struct HydrationTests {
    @Test func quickWaterSavesAsStandaloneHydration() throws {
        let entry = HydrationEntry(id: UUID(), drink: .water, date: .now, milliliters: 325)
        let sample = try #require(try NutritionHealthService.makeSample(for: entry) as? HKQuantitySample)
        let retry = try NutritionHealthService.makeSample(for: entry)

        #expect(sample.quantityType.identifier == HKQuantityTypeIdentifier.dietaryWater.rawValue)
        #expect(sample.quantity.doubleValue(for: .literUnit(with: .milli)) == 325)
        #expect(sample.startDate == entry.date)
        #expect(sample.endDate == entry.date)
        let syncID = try #require(sample.metadata?[HKMetadataKeySyncIdentifier] as? String)
        #expect(syncID == retry.metadata?[HKMetadataKeySyncIdentifier] as? String)
    }

    @Test func quickCoffeeKeepsItsNameAndCountsTheVolumeOnce() throws {
        let entry = HydrationEntry(id: UUID(), drink: .coffee, date: .now, milliliters: 240)
        let sample = try #require(try NutritionHealthService.makeSample(for: entry) as? HKCorrelation)

        #expect(sample.metadata?[HKMetadataKeyFoodType] as? String == "Coffee")
        #expect(sample.startDate == entry.date)
        #expect(sample.objects.count == 1)
        let water = try #require(sample.objects(for: HKQuantityType(.dietaryWater)).first as? HKQuantitySample)
        #expect(water.quantity.doubleValue(for: .literUnit(with: .milli)) == 240)
    }

    @Test func rejectsInvalidHydrationAmountsAndFutureTimes() {
        for amount in [nil, 0, -1, .infinity, .nan, 5_001] as [Double?] {
            let entry = HydrationEntry(id: UUID(), drink: .water, date: .now, milliliters: amount)
            #expect(throws: NutritionError.self) { try NutritionHealthService.makeSample(for: entry) }
        }
        let entry = HydrationEntry(id: UUID(), drink: .coffee, date: .now.addingTimeInterval(120), milliliters: 240)
        #expect(throws: NutritionError.self) { try NutritionHealthService.makeSample(for: entry) }
    }

    @Test func manualDrinkCanSaveVolumeWithoutInventingCalories() throws {
        let entry = NutritionEntry(id: UUID(), title: "Tea", date: .now, items: [
            FoodItem(name: "Tea", portion: "300 mL", hydrationMilliliters: 300)
        ])
        let sample = try NutritionHealthService.makeSample(for: entry)
        #expect(sample.objects.count == 1)
        let water = try #require(sample.objects(for: HKQuantityType(.dietaryWater)).first as? HKQuantitySample)
        #expect(water.quantity.doubleValue(for: .literUnit(with: .milli)) == 300)
        #expect(sample.objects(for: HKQuantityType(.dietaryEnergyConsumed)).isEmpty)
    }
}
