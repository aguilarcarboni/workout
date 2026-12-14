import AVFoundation
import PhotosUI
import SwiftUI

struct NutritionEntryView: View {
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var photo: UIImage?
    @State private var selection: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var loadingPhoto = false
    @State private var context = ""
    @State private var draft = MealEstimate(
        title: "", items: [FoodItem(name: "", portion: "")], assumptions: ""
    )
    @State private var date = Date.now
    @State private var estimateTask: Task<Void, Never>?
    @State private var errorMessage: String?
    @State private var entryID = UUID()

    @State private var health = NutritionHealthService()

    private var entry: NutritionEntry {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return NutritionEntry(
            id: entryID, title: title.isEmpty ? draft.items.map(\.name).joined(separator: " + ") : title,
            date: date, items: draft.items
        )
    }

    private var isBusy: Bool { loadingPhoto || estimateTask != nil || health.isSaving }

    var body: some View {
        Form {
            Group {
                if #available(iOS 27.2, *) {
                    photoSection
                }
                if health.pendingSample == nil {
                    reviewSections($draft)
                }
            }
            .disabled(isBusy || health.pendingSample != nil)

            saveSection(entry)
        }
        .navigationTitle("Add Food or Drink")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.disabled(health.isSaving)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .interactiveDismissDisabled(health.isSaving)
        .fullScreenCover(isPresented: $showingCamera) {
            CameraView { image in
                selection = nil
                acceptPhoto(image)
                showingCamera = false
            } onCancel: {
                showingCamera = false
            }
            .ignoresSafeArea()
        }
        .task(id: selection) { await loadPhoto() }
        .onDisappear { estimateTask?.cancel() }
        .alert("Nutrition Log", isPresented: Binding(
            get: { errorMessage != nil || health.errorMessage != nil },
            set: { if !$0 { errorMessage = nil; health.errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil; health.errorMessage = nil }
        } message: {
            Text(errorMessage ?? health.errorMessage ?? "")
        }
    }

    @available(iOS 27.2, *)
    private var photoSection: some View {
        Section {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 240)
                    .clipShape(.rect(cornerRadius: 10))
                    .accessibilityLabel("Selected meal photo")
            }

            Button {
                Task { await openCamera() }
            } label: {
                Label("Take Photo", systemImage: "camera")
                    .foregroundStyle(Color.primary)
            }
            PhotosPicker(selection: $selection, matching: .images) {
                Label(photo == nil ? "Choose from Library" : "Choose Another Photo", systemImage: "photo")
                    .foregroundStyle(Color.primary)
            }

            if loadingPhoto { ProgressView("Loading photo…") }

            TextField("Portion or ingredients (optional)", text: $context, axis: .vertical)
                .lineLimit(1...4)

            Button {
                startEstimate()
            } label: {
                if estimateTask != nil {
                    ProgressView("Estimating nutrition…")
                } else {
                    Label("Estimate Nutrition", systemImage: "sparkles")
                        .foregroundStyle(photo == nil || context.count > 1_000 ? Color.secondary : Color.primary)
                }
            }
            .disabled(photo == nil || context.count > 1_000)
        } header: {
            Text("Meal Photo")
        } footer: {
            if context.count > 1_000 {
                Text("Keep your notes to 1,000 characters.")
            } else if let reason = FoodEstimator().unavailabilityReason {
                Text(reason)
            } else {
                Text("Apple Intelligence estimates nutrition on this device. Workout uses the photo only for this estimate.")
            }
        }
    }

    private func reviewSections(_ draft: Binding<MealEstimate>) -> some View {
        Group {
            Section("Meal or Drink") {
                TextField("Meal name (optional)", text: draft.title)
                DatePicker("Logged for", selection: $date, in: ...Date.now)
            }

            Section {
                ForEach(draft.items) { $item in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            TextField("Food or drink name", text: $item.name)
                                .font(.headline)
                            Button("Remove item", systemImage: "minus.circle") {
                                draft.wrappedValue.items.removeAll { $0.id == item.id }
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .frame(minWidth: 44, minHeight: 44)
                        }
                        TextField("Portion", text: $item.portion)
                        nutrientField("Calories", unit: "kcal", value: $item.calories)
                        nutrientField("Protein", unit: "g", value: $item.proteinGrams)
                        nutrientField("Carbohydrates", unit: "g", value: $item.carbohydrateGrams)
                        nutrientField("Total Fat", unit: "g", value: $item.fatGrams)
                        nutrientField("Drink Volume", unit: "mL", value: $item.hydrationMilliliters)
                    }
                    .padding(.vertical, 4)
                }

                Button {
                    draft.wrappedValue.items.append(FoodItem(name: "", portion: ""))
                } label: {
                    Label("Add Item", systemImage: "plus.circle")
                        .foregroundStyle(Color.primary)
                }
                .disabled(draft.wrappedValue.items.count >= 30)
            } header: {
                Text("Review Nutrition")
            } footer: {
                Text("Leave unknown values blank. Use 0 when you know a value is zero.")
            }

            if !draft.wrappedValue.assumptions.isEmpty {
                Section("Estimate Notes") {
                    Text(draft.wrappedValue.assumptions)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func nutrientField(_ title: String, unit: String, value: Binding<Double?>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("Unknown", value: value, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(maxWidth: 96)
                    .accessibilityLabel("\(title) in \(unit)")
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }

    private func saveSection(_ entry: NutritionEntry) -> some View {
        Section {
            LabeledContent("Calories", value: nutritionTotal(entry.calories, unit: "kcal"))
            LabeledContent("Protein", value: nutritionTotal(entry.proteinGrams, unit: "g"))
            LabeledContent("Carbohydrates", value: nutritionTotal(entry.carbohydrateGrams, unit: "g"))
            LabeledContent("Total Fat", value: nutritionTotal(entry.fatGrams, unit: "g"))
            if entry.hydrationMilliliters > 0 {
                LabeledContent("Drink Volume", value: "\(entry.hydrationMilliliters.formatted()) mL")
            }
            Button {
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
                        Label(health.pendingSample == nil ? "Save to Apple Health" : "Retry Apple Health Save", systemImage: "heart")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isBusy || (health.pendingSample == nil && (try? entry.validate()) == nil))
        } header: {
            Text("Meal Total")
        } footer: {
            if health.pendingSample != nil {
                Text("Apple Health hasn’t confirmed this save. Retry to submit the same entry.")
            }
        }
        .monospacedDigit()
    }

    private func nutritionTotal(_ value: Double?, unit: String) -> String {
        value.map { "\($0.formatted()) \(unit)" } ?? "Unknown"
    }

    private func openCamera() async {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorMessage = "Camera unavailable. Choose a photo from your library."
            return
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            errorMessage = "To take a photo, allow camera access in Settings → Apps → Workout → Camera."
            return
        }
        showingCamera = true
    }

    private func loadPhoto() async {
        guard let selected = selection else { return }
        loadingPhoto = true
        defer {
            if selection == selected { loadingPhoto = false }
        }
        do {
            guard let data = try await selected.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = "This photo couldn’t be opened. Choose another photo."
                return
            }
            try Task.checkCancellation()
            acceptPhoto(image)
        } catch is CancellationError {
            // A new selection superseded the current load.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func acceptPhoto(_ image: UIImage) {
        if photo != nil { context = "" }
        photo = image.preparedForEstimate()
    }

    @available(iOS 27.2, *)
    private func startEstimate() {
        guard !isBusy, let image = photo?.cgImage, context.count <= 1_000 else { return }
        estimateTask = Task { @MainActor in
            defer { estimateTask = nil }
            do {
                let result = try await FoodEstimator().estimate(image: image, context: context)
                try Task.checkCancellation()
                draft = result
            } catch is CancellationError {
                // Closing the form cancels the request.
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
