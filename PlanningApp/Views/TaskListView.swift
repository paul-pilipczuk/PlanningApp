import SwiftUI
import UIKit

struct TaskListView: View {
    let tab: PlanningTab
    @Binding var openingTaskID: UUID?
    @Binding var isAddingTask: Bool
    let onScrollOffset: ((CGFloat) -> Void)?
    let onTaskCreated: () -> Void
    var plan: TaskPlan? = nil

    @EnvironmentObject private var taskStore: TaskStore
    @EnvironmentObject private var preferences: AppPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedPlan: TaskPlan?
    @State private var createdPlan: TaskPlan?
    @State private var taskChoosingPlan: TaskItem?
    @State private var chosenPlanTransfer: PlanTaskTransfer?
    @State private var transferNeedingChoice: PlanTaskTransfer?
    @State private var confirmingPlanTransfer = false
    @State private var taskToEdit: TaskItem?
    @State private var taskPendingDeletion: TaskItem?
    @State private var planPendingDeletion: TaskPlan?
    @State private var editorDeletion: TaskItem?
    @State private var editorCopy: TaskItem?
    @State private var copyDraft: TaskItem?
    @State private var didCreateTask = false
    @State private var revealedDeletion: RevealedDeletion?
    @State private var draggedTaskID: UUID?
    @State private var dragGroupID: UUID?
    @State private var pendingDrop: PendingTaskDrop?
    @State private var pendingPlanID: UUID?
    @State private var dragPreviewFrame: CGRect?
    // Only the lifted preview observes continuous movement, not the lazy list.
    @State private var dragPosition = TaskDragPosition()
    @State private var hasPendingReorder = false
    @State private var reorderFeedback = 0
    @State private var taskFrames = TaskFrameCache()
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var minimumStageHeight = TaskCardMetrics.stageHeight
    @ScaledMetric(relativeTo: .body) private var minimumCardContentHeight = TaskCardMetrics.minimumContentHeight

    private enum RevealedDeletion: Equatable {
        case task(UUID)
        case plan(UUID)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isActiveOverview {
                if taskStore.standaloneTasks.isEmpty && taskStore.plans.isEmpty {
                    emptyActiveCanvas
                } else {
                    GeometryReader { viewport in
                        taskScrollView(minimumHeight: viewport.size.height)
                    }
                }
            } else {
                taskScrollView(minimumHeight: 0)
            }
            dragPreview
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
        // Keep touch locations and measured frames in one space. Resolve only
        // preview placement locally, avoiding iOS 17 lazy named-space offsets.
        .background {
            if isActiveOverview {
                GeometryReader { proxy in
                    Color.clear.preference(key: TaskListOriginPreferenceKey.self, value: proxy.frame(in: .global).origin)
                }
            }
        }
        .onPreferenceChange(TaskListOriginPreferenceKey.self) { taskFrames.origin = $0 }
        .onPreferenceChange(TaskFramePreferenceKey.self) { taskFrames.rows = $0 }
        .onPreferenceChange(ProgressFramePreferenceKey.self) { taskFrames.dropZones = $0 }
        .onPreferenceChange(PlanDropFramePreferenceKey.self) { taskFrames.plans = $0 }
        .sensoryFeedback(.selection, trigger: reorderFeedback) { _, _ in preferences.hapticFeedback }
        .onChange(of: tab) { _, _ in
            cancelDragging()
            revealedDeletion = nil
            taskFrames.rows = [:]
            taskFrames.dropZones = [:]
            taskFrames.plans = [:]
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelDragging() }
        }
        .onDisappear(perform: cancelDragging)
        .onChange(of: openingTaskID, initial: true) { _, id in
            guard let id, let task = visibleTasks.first(where: { $0.id == id }) else { return }
            openingTaskID = nil
            taskToEdit = task
        }
        .sheet(item: $selectedPlan) { selectedPlan in
            ActivePlanDetail(planID: selectedPlan.id)
        }
        .sheet(item: $taskChoosingPlan, onDismiss: {
            if let chosenPlanTransfer {
                self.chosenPlanTransfer = nil
                offerPlanTransfer(chosenPlanTransfer)
            }
        }) { task in
            NavigationStack {
                List(taskStore.plans) { plan in
                    Button(plan.title) {
                        chosenPlanTransfer = taskStore.planTransfer(for: task.id, to: plan.id)
                        taskChoosingPlan = nil
                    }
                }
                .navigationTitle("Move to Plan")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { taskChoosingPlan = nil } }
                }
            }
            .modifier(ReminderPresentation())
        }
        .confirmationDialog("Move task to \(transferNeedingChoice?.plan.title ?? "plan")?", isPresented: $confirmingPlanTransfer,
                            titleVisibility: .visible, presenting: transferNeedingChoice) { transfer in
            if let option = transfer.stageOption {
                Button(transfer.plan.workflow.isEnabled ? "Add \(option.label) to workflow" : "Enable workflow and keep \(option.label)") {
                    taskStore.moveTask(toPlan: transfer, keepingStage: true)
                }
            }
            Button(transfer.plan.workflow.isEnabled ? "Use plan workflow" : "Move without workflow") {
                taskStore.moveTask(toPlan: transfer)
            }
            Button("Cancel", role: .cancel) {}
        } message: { transfer in
            if transfer.plan.workflow.isEnabled, let option = transfer.stageOption {
                Text("This plan has no “\(option.label)” stage. Add it or start at “\(transfer.plan.workflow.markers[0].label)”.")
            } else {
                Text("Enable the plan’s workflow to keep this task’s current stage visible.")
            }
        }
        .onChange(of: confirmingPlanTransfer) { _, confirming in
            if !confirming { transferNeedingChoice = nil }
        }
        .sheet(isPresented: $isAddingTask, onDismiss: {
            if let createdPlan {
                self.createdPlan = nil
                selectedPlan = createdPlan
            }
        }) { editor(task: nil) }
        .sheet(item: $taskToEdit, onDismiss: {
            if let task = editorDeletion {
                editorDeletion = nil
                requestDeletion(task)
            } else if let draft = editorCopy {
                editorCopy = nil
                copyDraft = draft
            }
        }) { editor(task: $0) }
        .sheet(item: $copyDraft, onDismiss: {
            if didCreateTask { didCreateTask = false; onTaskCreated() }
        }) { draft in
            TaskEditorView(draft: draft, plan: taskStore.plan(for: draft.planID), groups: taskStore.groups, onSave: { title, description, groupID, reminder, progressID in
                let saved = taskStore.add(title: title, description: description, groupID: groupID, reminder: reminder, progressMarkerID: progressID, planID: draft.planID)
                didCreateTask = saved
                return saved
            }, onCreateGroup: { taskStore.createGroup(named: $0) })
        }
        .alert("Delete Task?", isPresented: Binding(
            get: { taskPendingDeletion != nil },
            set: { if !$0 { taskPendingDeletion = nil } }
        ), presenting: taskPendingDeletion) { task in
            Button("Delete", role: .destructive) { taskStore.delete(taskID: task.id) }
            Button("Cancel", role: .cancel) { }
        } message: { task in
            Text("“\(task.title)” will be removed from this device. This can’t be undone.")
        }
        .confirmPlanDeletion($planPendingDeletion) { plan in
            if taskStore.deletePlan(id: plan.id) { revealedDeletion = nil }
        }
    }

    private var isActiveOverview: Bool { tab == .active && plan == nil }

    @ViewBuilder
    private func taskScrollView(minimumHeight: CGFloat) -> some View {
        if let onScrollOffset {
            taskScrollContent(minimumHeight: minimumHeight).modifier(TaskScrollObserver { offset in
                if draggedTaskID == nil { onScrollOffset(offset) }
            })
        } else {
            taskScrollContent(minimumHeight: minimumHeight)
        }
    }

    private func taskScrollContent(minimumHeight: CGFloat) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let plan {
                    planRows(plan)
                } else if tab == .active {
                    if !taskStore.plans.isEmpty {
                        Text("Plans").font(.headline).accessibilityAddTraits(.isHeader)
                        ForEach(taskStore.plans) { plan in
                            planButton(plan)
                        }
                        Text("Standalone tasks").font(.headline).accessibilityAddTraits(.isHeader)
                            .padding(.top, 6)
                        if taskStore.standaloneTasks.isEmpty {
                            Text("No standalone tasks").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(taskStore.standaloneTasks.isEmpty ? [] : taskStore.activeRows) { row in
                        switch row {
                        case .group(let group, let isEmpty): groupHeader(group, isEmpty: isEmpty)
                        case .progress(let groupID, let marker, let isEmpty): progressHeader(marker, groupID: groupID, isEmpty: isEmpty).padding(.leading, 8)
                        case .task(let task, let up, let down):
                            taskRow(task, canMoveUp: up, canMoveDown: down)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("task.card.\(task.title)")
                                .padding(.leading, taskStore.progressConfiguration.isEnabled ? 8 : 0)
                        }
                    }
                } else if visibleTasks.isEmpty {
                    emptyState
                } else {
                    ForEach(taskStore.completedTasks) { task in taskRow(task) }
                }
                if isActiveOverview && !taskStore.standaloneTasks.isEmpty {
                    Color.clear.frame(height: 140).accessibilityHidden(true)
                }
            }
            .padding(16)
            .padding(.bottom, plan == nil ? 92 : 0)
            .frame(minHeight: minimumHeight, alignment: .top)
            .background {
                if isActiveOverview {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { isAddingTask = true }
                        .accessibilityHidden(true)
                }
            }
            .background { if onScrollOffset != nil { TaskScrollContentReader() } }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: taskStore.taskRevision)
        }
        .accessibilityIdentifier("taskList.\(tab.rawValue)")
        .id(tab)
    }

    private func planButton(_ plan: TaskPlan) -> some View {
        let count = taskStore.planProgress(for: plan.id)
        let deleteVisible = revealedDeletion == .plan(plan.id)
        let openPlan = {
            revealedDeletion = nil
            selectedPlan = plan
        }
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "folder").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title).font(.headline)
                    Text(count.total == 0 ? "No tasks yet" : "\(count.completed) of \(count.total) tasks complete")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !deleteVisible {
                    Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .padding(.vertical, 12)
            .padding(.leading, 12)
            .padding(.trailing, deleteVisible ? 0 : 12)
            .contentShape(Rectangle())
            .onTapGesture(perform: openPlan)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openPlan() }
            .accessibilityIdentifier("plan.row.\(plan.title)")
            .accessibilityAction(named: "Delete plan") { planPendingDeletion = plan }
            if deleteVisible {
                Button(role: .destructive, action: { planPendingDeletion = plan }) {
                    Text("Delete").frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .padding(.trailing, 12)
                .accessibilityLabel("Delete plan")
                .accessibilityIdentifier("plan.remove.\(plan.id)")
            }
        }
        .background(pendingPlanID == plan.id ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .modifier(RowDeleteSwipe { reveal in revealedDeletion = reveal ? .plan(plan.id) : nil })
        .background {
            if !taskStore.standaloneTasks.isEmpty {
                GeometryReader { proxy in
                    Color.clear.preference(key: PlanDropFramePreferenceKey.self, value: [plan.id: proxy.frame(in: .global)])
                }
            }
        }
    }

    @ViewBuilder
    private func planRows(_ plan: TaskPlan) -> some View {
        let count = taskStore.planProgress(for: plan.id)
        let completed = taskStore.completedPlanTasks(for: plan.id)
        if !plan.description.isEmpty {
            Text(plan.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("plan.details.description")
        }
        if count.total == 0 {
            ContentUnavailableView("No tasks yet", systemImage: "checklist",
                                   description: Text("Add a task to start working through this plan."))
        } else if count.total == count.completed && completed.isEmpty {
            ContentUnavailableView("Tasks archived", systemImage: "archivebox",
                                   description: Text("Find this plan’s finished tasks in Archived."))
        } else {
            ForEach(taskStore.activePlanSections(for: plan)) { section in
                if !section.tasks.isEmpty {
                    if plan.workflow.isEnabled {
                        Text(section.marker.label).font(.headline).accessibilityAddTraits(.isHeader)
                    }
                    ForEach(section.rows) { row in
                        let task = row.task
                        taskRow(task, canMoveUp: row.canMoveUp, canMoveDown: row.canMoveDown)
                    }
                }
            }
            if !completed.isEmpty {
                Text("Completed").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(completed) { task in taskRow(task) }
            }
        }
    }

    private func groupHeader(_ group: TaskGroup?, isEmpty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(group?.name ?? "General").font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("task.groupHeader.\(group?.id.uuidString ?? "general")")
            if isEmpty { Text("Drag a task here").font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, minHeight: isEmpty ? emptyDropHeight : 28, alignment: .leading)
        .padding(.top, 4)
        .background {
            if pendingDrop?.isGroupHeading == true && pendingDrop?.groupID == group?.id {
                RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.1))
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: ProgressFramePreferenceKey.self,
                    value: [ProgressDropTarget(groupID: group?.id, markerID: nil): expandedDropFrame(proxy.frame(in: .global))])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.groupDrop.\(group?.id.uuidString ?? "general")")
    }

    private func progressHeader(_ marker: ProgressMarker, groupID: UUID?, isEmpty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(marker.label).font(.caption.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("progress.section.\(groupID?.uuidString ?? "general").\(marker.id)")
            if isEmpty { Text("Drag a task here").font(.caption) }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: isEmpty ? emptyDropHeight : 24, alignment: .leading)
        .padding(.horizontal, isEmpty ? 10 : 0)
        .background {
            let isTarget = pendingDrop?.isGroupHeading == false && pendingDrop?.groupID == groupID && pendingDrop?.markerID == marker.id
            if isEmpty || isTarget {
                RoundedRectangle(cornerRadius: 14).fill(isTarget ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.04))
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: ProgressFramePreferenceKey.self,
                    value: [ProgressDropTarget(groupID: groupID, markerID: marker.id): expandedDropFrame(proxy.frame(in: .global))])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.drop.\(groupID?.uuidString ?? "general").\(marker.id)")
    }

    private var emptyDropHeight: CGFloat {
        TaskCardMetrics.minimumHeight(contentHeight: minimumCardContentHeight,
                                      stageHeight: taskStore.progressConfiguration.isEnabled ? minimumStageHeight : 0,
                                      stacked: typeSize.isAccessibilitySize)
    }

    /// Compact headings still receive a forgiving 44-point vertical drop region.
    private func expandedDropFrame(_ frame: CGRect) -> CGRect {
        frame.insetBy(dx: 0, dy: -max(0, (44 - frame.height) / 2))
    }

    private var emptyActiveCanvas: some View {
        Button { isAddingTask = true } label: {
            VStack(spacing: 8) {
                Text("Nothing active yet").font(.title2.bold()).foregroundStyle(.primary)
                Text("Tap to add a task or plan.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 92)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add task or plan")
        .accessibilityValue("Nothing active yet")
        .accessibilityHint("Opens the creation sheet.")
        .accessibilityIdentifier("task.emptyActive")
    }

    private var visibleTasks: [TaskItem] {
        if let plan { return taskStore.planTasks(for: plan.id) }
        return tab == .completed ? taskStore.completedTasks : taskStore.incompleteTasks
    }

    private func requestDeletion(_ task: TaskItem) {
        guard let current = taskStore.tasks.first(where: { $0.id == task.id && !$0.isArchived }) else { return }
        taskPendingDeletion = current
    }

    private func editor(task: TaskItem?) -> TaskEditorView {
        let editorPlan = taskStore.plan(for: task?.planID) ?? plan
        return TaskEditorView(task: task, plan: editorPlan,
                              onPlanCreated: task == nil && isActiveOverview ? { createdPlan = $0 } : nil,
                              groups: taskStore.groups, onSave: { title, description, groupID, reminder, progressID in
            if let task { taskStore.update(taskID: task.id, title: title, description: description, groupID: groupID, reminder: reminder, progressMarkerID: progressID) }
            else { taskStore.add(title: title, description: description, groupID: groupID, reminder: reminder, progressMarkerID: progressID, planID: editorPlan?.id) }
        }, onCreateGroup: { taskStore.createGroup(named: $0) }, onRequestDelete: task.map { savedTask in { editorDeletion = savedTask } }, onArchive: task.flatMap { savedTask in
            savedTask.isCompleted ? { taskStore.archive(taskID: savedTask.id) } : nil
        }, onRequestCopy: task.flatMap { savedTask in
            savedTask.isCompleted ? { editorCopy = savedTask.newTaskDraft(in: taskStore.groups) } : nil
        })
    }

    private func taskRow(_ task: TaskItem, canMoveUp: Bool = false, canMoveDown: Bool = false) -> some View {
        TaskRow(task: task, allowsDrag: plan == nil, canMoveUp: canMoveUp, canMoveDown: canMoveDown, isDeleteVisible: revealedDeletion == .task(task.id),
                onComplete: { revealedDeletion = nil; taskStore.toggleCompletion(for: task.id) },
                onTaskTap: { revealedDeletion = nil; taskToEdit = task },
                onLongPress: { taskToEdit = task },
                onConfigure: { taskToEdit = task },
                onMoveToPlan: isActiveOverview && !taskStore.plans.isEmpty ? { taskChoosingPlan = task } : nil,
                onCopy: task.isCompleted ? { copyDraft = task.newTaskDraft(in: taskStore.groups) } : nil, onArchive: task.isCompleted ? {
                    let archived = taskStore.archive(taskID: task.id)
                    if archived { revealedDeletion = nil }
                    return archived
                } : nil, onDelete: { requestDeletion(task) },
                onDragChanged: { location, translation in
                    guard tab == .active, plan == nil else { return }
                    beginDragging(task)
                    guard draggedTaskID == task.id else { return }
                    dragPosition.translation = translation
                    updateTaskOrder(for: location, source: task)
                }, onDragEnded: { location in
                    if draggedTaskID == task.id { endDragging(at: location) }
                }, onDragCancelled: {
                    if draggedTaskID == task.id { cancelDragging() }
                })
            .background {
                if tab == .active && plan == nil { taskFrameReader(for: task) }
            }
            .accessibilityAction(named: "Task details") { taskToEdit = task }
            .opacity(draggedTaskID == task.id ? 0 : 1)
            .modifier(RowDeleteSwipe { reveal in revealedDeletion = reveal ? .task(task.id) : nil })
    }

    private func taskFrameReader(for task: TaskItem) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(key: TaskFramePreferenceKey.self,
                value: [task.id: TaskRowGeometry(frame: proxy.frame(in: .global), groupID: taskStore.displayGroupID(for: task),
                    storedGroupID: task.groupID,
                    markerID: taskStore.progressConfiguration.isEnabled ? taskStore.progressMarker(for: task).id : nil)])
        }
    }

    @ViewBuilder private var dragPreview: some View {
        if let draggedTaskID, let task = taskStore.activeTasks(in: dragGroupID).first(where: { $0.id == draggedTaskID }), let dragPreviewFrame {
            TaskRow(task: previewTask(task), isDeleteVisible: false, onComplete: {}, onTaskTap: {}, onLongPress: {}, onConfigure: {}, onCopy: nil, onArchive: nil, onDelete: {}, onDragChanged: { _, _ in }, onDragEnded: { _ in }, onDragCancelled: {})
                .frame(width: dragPreviewFrame.width).scaleEffect(1.035).shadow(color: .black.opacity(0.45), radius: 14, y: 8)
                .modifier(TaskDragPreviewPosition(position: dragPosition, frame: dragPreviewFrame, frames: taskFrames))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func beginDragging(_ task: TaskItem) {
        guard draggedTaskID == nil, let frame = taskFrames.rows[task.id]?.frame else { return }
        dragGroupID = task.groupID
        pendingDrop = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.8)) {
            draggedTaskID = task.id
            dragPreviewFrame = frame
        }
        hasPendingReorder = false
    }

    private func updateTaskOrder(for location: CGPoint, source current: TaskItem) {
        guard let draggedTaskID, current.id == draggedTaskID else { return }
        let targetPlanID = taskFrames.planTarget(at: location)
        if targetPlanID != pendingPlanID {
            pendingPlanID = targetPlanID
            if targetPlanID != nil {
                pendingDrop = nil
                reorderFeedback += 1
            }
        }
        if targetPlanID != nil { return }
        let currentMarker = taskStore.progressConfiguration.isEnabled ? taskStore.progressMarker(for: current).id : nil
        if let target = taskFrames.dropTarget(at: location) {
            let markerID = target.markerID ?? currentMarker
            if let pendingDrop, pendingDrop.groupID == target.groupID, pendingDrop.markerID == markerID,
               pendingDrop.isGroupHeading == (target.markerID == nil), pendingDrop.anchorRowID == nil { return }
            let destination = taskStore.displayedActiveTasks(in: target.groupID, progressMarkerID: markerID).first { $0.id != draggedTaskID }
            setPendingDrop(PendingTaskDrop(groupID: target.groupID, markerID: markerID, beforeID: destination?.id,
                                           isGroupHeading: target.markerID == nil))
            return
        }
        if let target = taskFrames.rows.first(where: { $0.key != draggedTaskID && $0.value.frame.contains(location) }),
           target.value.groupID != taskStore.displayGroupID(for: current) || target.value.storedGroupID != current.groupID || target.value.markerID != currentMarker {
            let placeAfter = location.y > target.value.frame.midY
            if let pendingDrop, pendingDrop.groupID == target.value.groupID, pendingDrop.markerID == target.value.markerID,
               pendingDrop.anchorRowID == target.key, pendingDrop.placeAfter == placeAfter { return }
            var beforeID: UUID? = target.key
            if placeAfter {
                let lane = taskStore.displayedActiveTasks(in: target.value.groupID, progressMarkerID: target.value.markerID)
                if let index = lane.firstIndex(where: { $0.id == target.key }) {
                    beforeID = lane.dropFirst(index + 1).first { $0.id != draggedTaskID }?.id
                }
            }
            setPendingDrop(PendingTaskDrop(groupID: target.value.groupID, markerID: target.value.markerID,
                                           beforeID: beforeID, isGroupHeading: false, anchorRowID: target.key, placeAfter: placeAfter))
            return
        }
        if pendingDrop != nil { pendingDrop = nil }
        let candidates = taskStore.activeTasks(in: dragGroupID, progressMarkerID: currentMarker)
        guard let currentIndex = candidates.firstIndex(where: { $0.id == draggedTaskID }) else { return }

        if currentIndex > 0,
           let previousFrame = taskFrames.rows[candidates[currentIndex - 1].id]?.frame,
           location.y < previousFrame.midY {
            if taskStore.move(taskID: draggedTaskID, before: candidates[currentIndex - 1].id, persist: false) {
                hasPendingReorder = true
                reorderFeedback += 1
            }
        } else if currentIndex < candidates.count - 1,
                  let nextFrame = taskFrames.rows[candidates[currentIndex + 1].id]?.frame,
                  location.y > nextFrame.midY {
            let moved: Bool
            if currentIndex + 1 == candidates.count - 1 {
                moved = taskStore.moveToEnd(taskID: draggedTaskID, persist: false)
            } else {
                moved = taskStore.move(taskID: draggedTaskID, before: candidates[currentIndex + 2].id, persist: false)
            }
            if moved {
                hasPendingReorder = true
                reorderFeedback += 1
            }
        }
    }
    private func setPendingDrop(_ drop: PendingTaskDrop) {
        guard pendingDrop != drop else { return }
        pendingDrop = drop
        reorderFeedback += 1
    }

    private func previewTask(_ task: TaskItem) -> TaskItem {
        var preview = task
        if let markerID = pendingDrop?.markerID { preview.progressMarkerID = markerID }
        return preview
    }

    private func endDragging(at location: CGPoint) {
        if let draggedTaskID, let planID = taskFrames.planTarget(at: location) {
            cancelDragging()
            if let transfer = taskStore.planTransfer(for: draggedTaskID, to: planID) {
                offerPlanTransfer(transfer)
            }
            return
        }
        if let draggedTaskID, let drop = pendingDrop {
            let moved = taskStore.move(taskID: draggedTaskID, toGroup: drop.groupID, progressMarkerID: drop.markerID,
                                       before: drop.beforeID, persist: false)
            hasPendingReorder = hasPendingReorder || moved
        }
        if hasPendingReorder { taskStore.persistTaskOrder() }
        clearDragging()
    }

    private func offerPlanTransfer(_ transfer: PlanTaskTransfer) {
        if transfer.stageOption == nil {
            taskStore.moveTask(toPlan: transfer)
        } else {
            transferNeedingChoice = transfer
            confirmingPlanTransfer = true
        }
    }

    private func cancelDragging() {
        guard draggedTaskID != nil || hasPendingReorder || pendingDrop != nil else { return }
        // A cancelled gesture never applies its pending group/progress destination.
        if hasPendingReorder { taskStore.cancelTaskOrderChanges() }
        clearDragging()
    }

    private func clearDragging() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
            draggedTaskID = nil
            dragGroupID = nil
            pendingDrop = nil
            pendingPlanID = nil
            dragPreviewFrame = nil
            dragPosition.translation = .zero
        }
        hasPendingReorder = false
    }

    private var emptyState: some View {
        ContentUnavailableView("Nothing completed yet", systemImage: "checkmark.circle",
                               description: Text("Completed plans will appear here."))
            .frame(maxWidth: .infinity, minHeight: 230)
    }

}

/// Reject vertical movement before the row swipe can compete with scrolling.
private struct RowDeleteSwipe: ViewModifier {
    let onSwipe: (Bool) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(HorizontalRowSwipe(onEnded: finish))
        } else {
            content.simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                finish(value.translation)
            })
        }
    }

    private func finish(_ translation: CGSize) {
        let horizontal = abs(translation.width)
        guard horizontal > 45, horizontal > abs(translation.height) else { return }
        onSwipe(translation.width < 0)
    }
}

@available(iOS 18.0, *)
private struct HorizontalRowSwipe: UIGestureRecognizerRepresentable {
    let onEnded: (CGSize) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .ended else { return }
        let translation = recognizer.translation(in: recognizer.view)
        onEnded(CGSize(width: translation.x, height: translation.y))
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = recognizer.velocity(in: recognizer.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

/// Retained by the list but observed only by the lifted preview.
private final class TaskDragPosition: ObservableObject {
    @Published var translation: CGSize = .zero
}

private struct TaskDragPreviewPosition: ViewModifier {
    @ObservedObject var position: TaskDragPosition
    let frame: CGRect
    let frames: TaskFrameCache

    func body(content: Content) -> some View {
        content.offset(x: frame.minX - frames.origin.x,
                       y: frame.minY - frames.origin.y + position.translation.height)
    }
}

enum TaskCardMetrics {
    static let minimumContentHeight: CGFloat = 44
    static let padding: CGFloat = 14
    static let spacing: CGFloat = 8
    static let stageHeight: CGFloat = 18

    static func minimumHeight(contentHeight: CGFloat, stageHeight: CGFloat, stacked: Bool) -> CGFloat {
        let controls = stacked ? spacing + minimumContentHeight : 0
        let stage = stageHeight > 0 ? spacing + stageHeight : 0
        return max(minimumContentHeight, contentHeight) + padding * 2 + controls + stage
    }
}

/// Geometry is an input to drag handling, not rendered state. Keep measurements
/// without invalidating the entire list every time the scroll position changes.
private final class TaskFrameCache {
    var origin: CGPoint = .zero
    var rows: [UUID: TaskRowGeometry] = [:]
    var plans: [UUID: CGRect] = [:]
    struct DropZone { let groupID: UUID?; let markerID: UUID?; let frame: CGRect }
    var dropZones: [ProgressDropTarget: CGRect] = [:]

    func planTarget(at point: CGPoint) -> UUID? {
        guard point.y >= origin.y else { return nil }
        return plans.first { $0.value.contains(point) }?.key
    }

    /// Expanded header regions can touch; choose the nearest heading deterministically.
    func dropTarget(at point: CGPoint) -> DropZone? {
        var nearest: DropZone?
        for (target, frame) in dropZones where frame.contains(point) {
            let zone = DropZone(groupID: target.groupID, markerID: target.markerID, frame: frame)
            if let current = nearest {
                let distance = abs(zone.frame.midY - point.y)
                let previous = abs(current.frame.midY - point.y)
                if distance < previous || (distance == previous && zone.markerID != nil && current.markerID == nil) { nearest = zone }
            } else { nearest = zone }
        }
        return nearest
    }
}

private struct PlanDropFramePreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct PendingTaskDrop: Equatable {
    let groupID: UUID?
    let markerID: UUID?
    let beforeID: UUID?
    let isGroupHeading: Bool
    var anchorRowID: UUID? = nil
    var placeAfter = false
}

private struct TaskRowGeometry: Equatable {
    let frame: CGRect
    let groupID: UUID?
    let storedGroupID: UUID?
    let markerID: UUID?
}

private struct ProgressDropTarget: Hashable {
    let groupID: UUID?
    let markerID: UUID?
}

private struct ProgressFramePreferenceKey: PreferenceKey {
    static var defaultValue: [ProgressDropTarget: CGRect] = [:]
    static func reduce(value: inout [ProgressDropTarget: CGRect], nextValue: () -> [ProgressDropTarget: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct TaskFramePreferenceKey: PreferenceKey { static var defaultValue: [UUID: TaskRowGeometry] = [:]; static func reduce(value: inout [UUID: TaskRowGeometry], nextValue: () -> [UUID: TaskRowGeometry]) { value.merge(nextValue(), uniquingKeysWith: { _, new in new }) } }

private struct TaskRow: View {
    let task: TaskItem
    var allowsDrag = true
    var canMoveUp = false
    var canMoveDown = false
    let isDeleteVisible: Bool
    let onComplete: () -> Void
    let onTaskTap: () -> Void
    let onLongPress: () -> Void
    let onConfigure: () -> Void
    var onMoveToPlan: (() -> Void)? = nil
    let onCopy: (() -> Void)?
    let onArchive: (() -> Bool)?
    let onDelete: () -> Void
    let onDragChanged: (CGPoint, CGSize) -> Void
    let onDragEnded: (CGPoint) -> Void
    let onDragCancelled: () -> Void
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var minimumContentHeight = TaskCardMetrics.minimumContentHeight

    var body: some View {
        VStack(alignment: .leading, spacing: TaskCardMetrics.spacing) {
            if typeSize.isAccessibilitySize {
                details
                HStack {
                    completion
                    Spacer()
                    actions
                }
            } else {
                HStack(spacing: 12) {
                    completion
                    details
                    actions
                }
            }
            if taskStore.progressConfiguration(for: task).isEnabled {
                TaskProgressIndicator(task: task)
            }
        }
        .padding(TaskCardMetrics.padding)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var completion: some View {
        Button(action: onComplete) {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(task.isCompleted ? Color.green : Color.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(task.isCompleted ? "Mark \(task.title) active" : "Complete \(task.title)")
        .accessibilityValue(task.isCompleted ? "Completed" : "Active")
    }

    private var details: some View {
        primaryInteraction
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Task details: \(task.title)")
            .accessibilityValue(task.description)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTaskTap() }
            .accessibilityAction(named: "Task details", onLongPress)
            .accessibilityActions {
                if !task.isCompleted { moveCommands }
                if let onMoveToPlan { Button("Move to plan", action: onMoveToPlan) }
                if let onCopy { Button("Copy", action: onCopy) }
                if let onArchive { Button("Archive") { _ = onArchive() } }
                Button("Delete", role: .destructive, action: onDelete)
            }
    }

    @ViewBuilder private var actions: some View {
        if isDeleteVisible {
            TaskRemovalButton(task: task, onArchive: onArchive, onDelete: onDelete)
                .buttonStyle(.bordered)
                .tint(task.isCompleted ? .accentColor : .red)
        } else {
            Menu {
                Button("Edit", systemImage: "pencil", action: onConfigure)
                if !task.isCompleted {
                    moveCommands
                }
                if let onMoveToPlan { Button("Move to plan", systemImage: "folder", action: onMoveToPlan) }
                if let onCopy { Button("Copy", systemImage: "doc.on.doc", action: onCopy) }
                if let onArchive { Button("Archive", systemImage: "archivebox") { _ = onArchive() } }
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Actions for \(task.title)")
        }
    }

    @ViewBuilder private var moveCommands: some View {
        if canMoveUp {
            Button("Move up", systemImage: "arrow.up") { taskStore.moveOnePosition(task, down: false) }
        }
        if canMoveDown {
            Button("Move down", systemImage: "arrow.down") { taskStore.moveOnePosition(task, down: true) }
        }
    }

    private var primaryInteraction: some View {
        taskContent.overlay {
            if task.isCompleted || isDeleteVisible || !allowsDrag {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(perform: onTaskTap)
                    .onLongPressGesture(perform: onLongPress)
            } else {
                TaskPressSurface(enabled: scenePhase == .active, onTap: onTaskTap, onHold: onLongPress,
                                 onMove: onDragChanged, onEnd: onDragEnded, onCancel: onDragCancelled)
                    .accessibilityHidden(true)
            }
        }
    }

    private var taskContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(task.title).strikethrough(task.isCompleted)
                .foregroundStyle(.primary)
            if !task.description.isEmpty {
                Text(task.description).lineLimit(1).font(.subheadline)
                    .foregroundStyle(Color.primary.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, minHeight: max(TaskCardMetrics.minimumContentHeight, minimumContentHeight), alignment: .leading)
        .contentShape(Rectangle())
    }

}

private struct TaskListOriginPreferenceKey: PreferenceKey {
    static var defaultValue: CGPoint = .zero
    static func reduce(value: inout CGPoint, nextValue: () -> CGPoint) { value = nextValue() }
}

/// A normal pan belongs to the enclosing scroll view. Only a stationary hold
/// recognizes before its pan, allowing the same finger to move the lifted row.
private struct TaskPressSurface: UIViewRepresentable {
    let enabled: Bool
    let onTap: () -> Void
    let onHold: () -> Void
    let onMove: (CGPoint, CGSize) -> Void
    let onEnd: (CGPoint) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let press = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.press(_:)))
        press.delegate = coordinator
        press.minimumPressDuration = 0.35
        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tap))
        tap.require(toFail: press)
        view.addGestureRecognizer(press)
        view.addGestureRecognizer(tap)
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.surface = self
        view.isUserInteractionEnabled = enabled
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        // At accessibility text sizes the large content viewer also monitors holds.
        // Let both recognize a hold on task text while keeping scrolling exclusive.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer is UILongPressGestureRecognizer
        }

        var surface: TaskPressSurface
        private var origin: CGPoint?
        private var moving = false

        init(_ surface: TaskPressSurface) { self.surface = surface }

        @objc func tap() { if surface.enabled { surface.onTap() } }

        @objc func press(_ gesture: UILongPressGestureRecognizer) {
            let location = gesture.location(in: gesture.view?.window)
            switch gesture.state {
            case .began:
                origin = location
                moving = false
            case .changed:
                guard surface.enabled, let origin else { return }
                let delta = CGSize(width: location.x - origin.x, height: location.y - origin.y)
                guard moving || abs(delta.height) >= 6 else { return }
                moving = true
                surface.onMove(location, delta)
            case .ended:
                guard origin != nil else { return }
                origin = nil
                if !surface.enabled { surface.onCancel() }
                else if moving { surface.onEnd(location) }
                else { surface.onHold() }
                moving = false
            case .cancelled, .failed:
                origin = nil
                if moving { surface.onCancel() }
                moving = false
            default: break
            }
        }
    }
}
