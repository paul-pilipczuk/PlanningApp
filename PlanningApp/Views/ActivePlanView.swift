import SwiftUI

struct ActivePlanDetail: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingTask = false
    @State private var isEditingWorkflow = false
    let planID: UUID

    var body: some View {
        NavigationStack {
            if let plan = taskStore.plan(for: planID) {
                TaskListView(tab: .active, openingTaskID: .constant(nil), isAddingTask: $isAddingTask,
                             onScrollOffset: { _ in }, onTaskCreated: {}, plan: plan)
                    .navigationTitle(plan.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                        ToolbarItemGroup(placement: .primaryAction) {
                            Menu {
                                Button("Edit workflow", systemImage: "list.bullet") { isEditingWorkflow = true }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .accessibilityLabel("Plan actions")
                            .accessibilityIdentifier("plan.actions")

                            Button("Add task", systemImage: "plus") { isAddingTask = true }
                                .labelStyle(.iconOnly)
                                .accessibilityIdentifier("plan.task.add")
                        }
                    }
                    .sheet(isPresented: $isEditingWorkflow) {
                        TaskProgressSettingsView(configuration: plan.workflow, planID: plan.id)
                    }
            }
        }
        .modifier(ReminderPresentation())
    }
}

struct NewPlanEditor: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var confirmingDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                    .accessibilityIdentifier("plan.title")
                if let error = taskStore.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
            }
            .navigationTitle("New Plan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if title.isEmpty { dismiss() } else { confirmingDiscard = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if taskStore.createPlan(title: title) != nil { dismiss() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("plan.save")
                }
            }
        }
        .modifier(ReminderPresentation())
        .protectDraft(!title.isEmpty, confirming: $confirmingDiscard) { dismiss() }
    }
}
