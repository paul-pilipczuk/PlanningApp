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
                             onScrollOffset: nil, onTaskCreated: {}, plan: plan)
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
