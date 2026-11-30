import SwiftUI

struct ActivePlanDetail: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingTask = false
    @State private var editingPlan: TaskPlan?
    let planID: UUID

    var body: some View {
        NavigationStack {
            if let plan = taskStore.plan(for: planID) {
                TaskListView(tab: .active, openingTaskID: .constant(nil), isAddingTask: $isAddingTask,
                             onScrollOffset: nil, onTaskCreated: {}, plan: plan)
                    .navigationTitle(plan.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                        ToolbarItemGroup(placement: .primaryAction) {
                            Button("Edit plan", systemImage: "pencil") { editingPlan = plan }
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("plan.edit")

                            Button("Add task", systemImage: "plus") { isAddingTask = true }
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("plan.task.add")
                        }
                    }
            }
        }
        .sheet(item: $editingPlan, onDismiss: {
            if taskStore.plan(for: planID) == nil { dismiss() }
        }) { plan in
            EditPlanView(plan: plan)
        }
        .modifier(ReminderPresentation())
    }
}

enum PlanEditorField: Hashable { case title, description }

struct PlanEditorFields: View {
    @Binding var draft: TaskPlan
    var focus: FocusState<PlanEditorField?>.Binding
    @State private var editingWorkflow = false

    var body: some View {
        Section("Plan") {
            TextField("Title", text: $draft.title)
                .textInputAutocapitalization(.sentences)
                .focused(focus, equals: .title)
                .submitLabel(.done)
                .onSubmit { focus.wrappedValue = nil }
                .accessibilityIdentifier("plan.title")
        }
        Section("Description") {
            TextEditor(text: $draft.description)
                .frame(minHeight: 90)
                .focused(focus, equals: .description)
                .accessibilityLabel("Description")
                .accessibilityIdentifier("plan.description")
        }
        Section("Workflow") {
            Toggle("Use workflow stages", isOn: $draft.workflow.isEnabled)
                .accessibilityIdentifier("plan.workflowEnabled")
            if draft.workflow.isEnabled {
                Button("Edit stages", systemImage: "list.bullet") {
                    focus.wrappedValue = nil
                    editingWorkflow = true
                }
                .accessibilityIdentifier("plan.stages")
                .sheet(isPresented: $editingWorkflow) {
                    TaskProgressSettingsView(configuration: draft.workflow) { draft.workflow = $0 }
                }
            }
        }
    }
}

private struct EditPlanView: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TaskPlan
    @State private var confirmingDiscard = false
    @State private var planPendingDeletion: TaskPlan?
    @FocusState private var focus: PlanEditorField?
    let plan: TaskPlan

    init(plan: TaskPlan) {
        self.plan = plan
        _draft = State(initialValue: plan)
    }

    var body: some View {
        NavigationStack {
            Form {
                PlanEditorFields(draft: $draft, focus: $focus)
                if let error = taskStore.errorMessage {
                    Section { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Button("Delete plan", role: .destructive) {
                        focus = nil
                        planPendingDeletion = plan
                    }
                    .accessibilityIdentifier("plan.delete")
                    .confirmPlanDeletion($planPendingDeletion) { plan in
                        if taskStore.deletePlan(id: plan.id) { dismiss() }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focus != nil { KeyboardDismissBar { focus = nil } }
            }
            .navigationTitle("Edit Plan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft != plan { confirmingDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if taskStore.updatePlan(id: plan.id, title: draft.title, description: draft.description, workflow: draft.workflow) {
                            dismiss()
                        }
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("plan.save")
                }
            }
        }
        .modifier(ReminderPresentation())
        .protectDraft(draft != plan, confirming: $confirmingDiscard) { dismiss() }
    }
}

extension View {
    func confirmPlanDeletion(_ pending: Binding<TaskPlan?>, onConfirm: @escaping (TaskPlan) -> Void) -> some View {
        alert("Delete plan?", isPresented: Binding(
            get: { pending.wrappedValue != nil },
            set: { if !$0 { pending.wrappedValue = nil } }
        ), presenting: pending.wrappedValue) { plan in
            Button("Delete", role: .destructive) { onConfirm(plan) }
            Button("Cancel", role: .cancel) {}
        } message: { plan in
            Text("“\(plan.title)” will be permanently deleted. Its tasks will become standalone and stay in their current tabs.")
        }
    }
}
