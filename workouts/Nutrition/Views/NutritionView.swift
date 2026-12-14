import SwiftUI

struct NutritionView: View {
    @State private var activeSheet: LogSheet?
    @State private var confirmation: String?

    private enum LogSheet: String, Identifiable {
        case food, water, coffee
        var id: Self { self }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        activeSheet = .food
                    } label: {
                        Label("Add Food or Drink", systemImage: "fork.knife")
                            .foregroundStyle(Color.primary)
                    }
                } footer: {
                    Text("Enter nutrition by hand or estimate it from a photo with Apple Intelligence.")
                }

                Section {
                    Button {
                        activeSheet = .water
                    } label: {
                        Label("Log Water", systemImage: "drop")
                            .foregroundStyle(Color.primary)
                    }

                    Button {
                        activeSheet = .coffee
                    } label: {
                        Label("Log Coffee", systemImage: "cup.and.saucer")
                            .foregroundStyle(Color.primary)
                    }
                } header: {
                    Text("Quick Hydration")
                } footer: {
                    Text("Save the amount you drank to Apple Health.")
                }

                if let confirmation {
                    Label(confirmation, systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .navigationTitle("Nutrition")
            .sheet(item: $activeSheet) { sheet in
                NavigationStack {
                    switch sheet {
                    case .food:
                        NutritionEntryView { confirmation = "Nutrition saved to Apple Health" }
                    case .water:
                        HydrationView(drink: .water) { confirmation = "Water saved to Apple Health" }
                    case .coffee:
                        HydrationView(drink: .coffee) { confirmation = "Coffee volume saved to Apple Health" }
                    }
                }
            }
        }
    }
}
