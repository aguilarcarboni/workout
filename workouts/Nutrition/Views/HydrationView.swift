import SwiftUI

struct HydrationView: View {
    let drink: HydrationDrink
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var health = NutritionHealthService()
    @State private var milliliters: Double?
    @State private var date = Date.now
    @State private var id = UUID()
    @FocusState private var amountFocused: Bool

    init(drink: HydrationDrink, onSave: @escaping () -> Void) {
        self.drink = drink
        self.onSave = onSave
        _milliliters = State(initialValue: drink == .water ? 250 : 240)
    }

    private var presets: [Double] {
        switch drink {
        case .water: [150, 250, 330, 500, 750, 1_000]
        case .coffee: [30, 120, 180, 240, 350, 470]
        }
    }

    private var entry: HydrationEntry {
        HydrationEntry(id: id, drink: drink, date: date, milliliters: milliliters)
    }

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 8) {
                    ForEach(presets, id: \.self) { amount in
                        Button {
                            amountFocused = false
                            milliliters = amount
                        } label: {
                            Text("\(amount.formatted()) mL")
                                .font(.subheadline.weight(milliliters == amount ? .semibold : .regular))
                                .monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(milliliters == amount ? Color.accentColor.opacity(0.25) : Color(.systemGray6))
                                }
                                .foregroundStyle(Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(milliliters == amount ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)

                LabeledContent("Volume") {
                    HStack(spacing: 4) {
                        TextField("Amount", value: $milliliters, format: .number)
                            .keyboardType(.decimalPad)
                            .focused($amountFocused)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .accessibilityLabel("Volume in milliliters")
                        Text("mL").foregroundStyle(.secondary)
                    }
                }

                DatePicker("Drank at", selection: $date, in: ...Date.now)
            } header: {
                Text("Amount")
            } footer: {
                if let milliliters, !(1...5_000).contains(milliliters) {
                    Text("Enter 1 to 5,000 mL.")
                }
            }
            .disabled(health.isSaving || health.pendingSample != nil)

            Section {
                Button {
                    amountFocused = false
                    Task {
                        if await health.save({ try NutritionHealthService.makeSample(for: entry) }) {
                            onSave()
                            dismiss()
                        }
                    }
                } label: {
                    Group {
                        if health.isSaving {
                            ProgressView("Saving…")
                        } else {
                            Label(health.pendingSample == nil ? "Save to Apple Health" : "Retry Apple Health Save",
                                  systemImage: "heart")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.borderedProminent)
                .disabled(health.isSaving || (health.pendingSample == nil && (try? entry.validatedVolume()) == nil))
            } footer: {
                if health.pendingSample != nil {
                    Text("Apple Health hasn’t confirmed this save. Retry to submit the same entry.")
                } else if drink == .coffee {
                    Text("Saves drink volume to Health. Use Food or Drink to include calories or macros in the same entry.")
                }
            }
        }
        .navigationTitle("Log \(drink.rawValue)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.disabled(health.isSaving)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { amountFocused = false }
            }
        }
        .interactiveDismissDisabled(health.isSaving)
        .alert("Couldn’t Save \(drink.rawValue)", isPresented: Binding(
            get: { health.errorMessage != nil },
            set: { if !$0 { health.errorMessage = nil } }
        )) {
            Button("OK") { health.errorMessage = nil }
        } message: {
            Text(health.errorMessage ?? "")
        }
    }
}
