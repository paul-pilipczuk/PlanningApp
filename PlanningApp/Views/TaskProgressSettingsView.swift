import SwiftUI

/// Draft editing keeps label removal/reordering reversible until one atomic save.
struct TaskProgressSettingsView: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProgressConfiguration
    @State private var editingLabel: ProgressMarker?
    @State private var isEditingName = false
    @State private var name = ""
    @State private var confirmingDiscard = false
    @State private var editMode: EditMode = .inactive
    private let original: ProgressConfiguration
    private let saveDraft: ((ProgressConfiguration) -> Void)?

    init(configuration: ProgressConfiguration, saveDraft: ((ProgressConfiguration) -> Void)? = nil) {
        self.saveDraft = saveDraft
        original = configuration
        _draft = State(initialValue: configuration)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(draft.markers) { marker in
                        Group {
                            if editMode.isEditing {
                                Text(marker.label).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            } else {
                                Button { openLabel(marker) } label: {
                                    Text(marker.label)
                                        .foregroundStyle(.primary)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Edit \(marker.label)")
                            }
                        }
                        .deleteDisabled(draft.markers.count == 1)
                        .accessibilityIdentifier("progress.label.\(marker.id)")
                        .accessibilityActions {
                            Button("Move up") { move(marker, by: -1) }
                            Button("Move down") { move(marker, by: 1) }
                            if draft.markers.count > 1 {
                                Button("Remove label") { draft.markers.removeAll { $0.id == marker.id } }
                            }
                        }
                    }
                    .onDelete { offsets in
                        guard draft.markers.count > offsets.count else { return }
                        draft.markers.remove(atOffsets: offsets)
                    }
                    .onMove { draft.markers.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    HStack { Text("Labels"); Spacer(); EditButton() }.textCase(nil)
                } footer: {
                    Text("Tap a label to rename it. Edit to reorder or remove labels. The first label starts new tasks. Removed labels move their tasks to the first remaining label when saved. Keep at least one label.")
                }
                Section {
                    Button("Add label", systemImage: "plus") { openLabel(nil) }
                        .accessibilityIdentifier("progress.addLabel")
                }
                if let error = taskStore.errorMessage {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .environment(\.editMode, $editMode)
            .navigationTitle(saveDraft == nil ? "Progress labels" : "Workflow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if draft != original { confirmingDiscard = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let saveDraft {
                            saveDraft(draft)
                            dismiss()
                        } else if taskStore.updateProgressConfiguration(draft) {
                            dismiss()
                        }
                    }
                    .disabled(!draft.isValid || draft == original)
                    .accessibilityIdentifier("progress.saveLabels")
                }
            }
            .navigationDestination(isPresented: $isEditingName) {
                ProgressLabelEditor(marker: editingLabel, labels: draft.markers, name: $name) { newName in
                    if let marker = editingLabel, let index = draft.markers.firstIndex(where: { $0.id == marker.id }) {
                        draft.markers[index].label = newName
                    } else {
                        draft.markers.append(ProgressMarker(label: newName))
                    }
                }
            }
        }
        .modifier(ReminderPresentation())
        .protectDraft(draft != original || (isEditingName && name != (editingLabel?.label ?? "")),
                      confirming: $confirmingDiscard) { dismiss() }
    }

    private func openLabel(_ marker: ProgressMarker?) {
        editingLabel = marker
        name = marker?.label ?? ""
        isEditingName = true
    }

    private func move(_ marker: ProgressMarker, by offset: Int) {
        guard let index = draft.markers.firstIndex(where: { $0.id == marker.id }),
              draft.markers.indices.contains(index + offset) else { return }
        draft.markers.move(fromOffsets: IndexSet(integer: index), toOffset: offset > 0 ? index + 2 : index - 1)
    }
}

private struct ProgressLabelEditor: View {
    let marker: ProgressMarker?
    let labels: [ProgressMarker]
    @Binding var name: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var discard = false
    @FocusState private var isFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDuplicate: Bool {
        labels.contains { $0.id != marker?.id && ProgressConfiguration.nameKey($0.label) == ProgressConfiguration.nameKey(trimmedName) }
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name, axis: .vertical)
                    .textInputAutocapitalization(.sentences)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit { isFocused = false }
                    .accessibilityIdentifier("progress.labelName")
            } footer: {
                if isDuplicate { Text("A label with this name already exists.") }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isFocused {
                KeyboardDismissBar { isFocused = false }
            }
        }
        .navigationBarBackButtonHidden()
        .navigationTitle(marker == nil ? "New label" : "Edit label")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if name == (marker?.label ?? "") { dismiss() } else { discard = true }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(trimmedName); dismiss() }
                    .disabled(trimmedName.isEmpty || isDuplicate)
                    .accessibilityIdentifier("progress.saveLabel")
            }
        }
        .task { isFocused = true }
        .discardConfirmation($discard) { dismiss() }
    }
}

/// Shows the task's position in its workflow.
struct TaskProgressIndicator: View {
    @ScaledMetric(relativeTo: .caption) private var minimumStageHeight = TaskCardMetrics.stageHeight
    let task: TaskItem
    @EnvironmentObject private var taskStore: TaskStore

    var body: some View {
        let labels = taskStore.progressConfiguration(for: task).markers
        let progress = taskStore.progressPresentation(for: task)
        HStack(spacing: 12) {
            ProgressView(value: progress.fraction)
                .tint(.accentColor)
                .frame(minWidth: 44)
            Text(progress.label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .layoutPriority(1)
        }
            .frame(minHeight: minimumStageHeight, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress for \(task.title)")
            .accessibilityValue(progress.label)
            .accessibilityIdentifier("task.progress.\(task.id)")
            .accessibilityActions {
                if !task.isCompleted {
                    ForEach(labels) { label in
                        Button("Set progress to \(label.label)") {
                            taskStore.setProgress(taskID: task.id, markerID: label.id)
                        }
                    }
                }
            }
    }
}

struct TaskProgressSlider: View {
    @Binding var markerID: UUID?
    let labels: [ProgressMarker]

    private var selectedIndex: Int {
        labels.firstIndex { $0.id == markerID } ?? 0
    }

    var body: some View {
        if labels.count > 1 {
            Slider(value: Binding(get: { Double(selectedIndex) }, set: { markerID = labels[Int($0.rounded())].id }),
                   in: 0...Double(labels.count - 1), step: 1)
                .accessibilityLabel("Task progress")
                .accessibilityValue(labels[selectedIndex].label)
                .accessibilityIdentifier("task.progressSlider")
        }
        // A growing label must not move the slider while a finger is on its thumb.
        Text(labels[selectedIndex].label)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("task.progressLabel")
    }
}
