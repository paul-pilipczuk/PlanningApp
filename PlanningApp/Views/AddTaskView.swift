import SwiftUI
import UserNotifications

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var taskStore: TaskStore
    let task: TaskItem?
    let groups: [TaskGroup]
    let plan: TaskPlan?
    let onPlanCreated: ((TaskPlan) -> Void)?
    let onSave: (String, String, UUID?, ReminderSettings, UUID?) -> Bool
    let onCreateGroup: (String) -> TaskGroup?
    let onRequestDelete: (() -> Void)?
    let onArchive: (() -> Bool)?
    let onRequestCopy: (() -> Void)?

    @State private var title: String
    @State private var kind: CreationKind = .task
    @State private var planDraft = TaskPlan(title: "")
    @State private var description: String
    @State private var groupID: UUID?
    @State private var progressMarkerID: UUID?
    @State private var reminder: ReminderSettings
    @State private var editorGroups: [TaskGroup]
    @State private var initial: TaskItem
    @Environment(\.scenePhase) private var scenePhase
    @State private var permissionDenied = false
    @State private var confirmingDiscard = false
    @State private var groupName = ""
    @State private var isCreatingGroup = false
    @FocusState private var focusedField: Field?
    @FocusState private var planFocus: PlanEditorField?

    private enum CreationKind: Hashable { case task, plan }
    private enum Field: Hashable { case title, description }
    private enum GroupChoice: Hashable { case general, existing(UUID), create }

    init(task: TaskItem? = nil, draft: TaskItem? = nil, plan: TaskPlan? = nil, onPlanCreated: ((TaskPlan) -> Void)? = nil, groups: [TaskGroup], onSave: @escaping (String, String, UUID?, ReminderSettings, UUID?) -> Bool, onCreateGroup: @escaping (String) -> TaskGroup?, onRequestDelete: (() -> Void)? = nil, onArchive: (() -> Bool)? = nil, onRequestCopy: (() -> Void)? = nil) {
        self.task = task
        self.plan = plan
        self.onPlanCreated = onPlanCreated
        self.groups = groups
        self.onSave = onSave
        self.onCreateGroup = onCreateGroup
        self.onRequestDelete = onRequestDelete
        self.onArchive = onArchive
        self.onRequestCopy = onRequestCopy
        let initial = task ?? draft ?? TaskItem(title: "")
        _initial = State(initialValue: initial)
        _title = State(initialValue: initial.title)
        _description = State(initialValue: initial.description)
        _groupID = State(initialValue: initial.groupID)
        _progressMarkerID = State(initialValue: initial.progressMarkerID)
        _reminder = State(initialValue: initial.reminder)
        _editorGroups = State(initialValue: groups)
    }

    var body: some View {
        NavigationStack {
            Form {
                if onPlanCreated != nil {
                    Picker("Create", selection: $kind) {
                        Text("Task").tag(CreationKind.task)
                        Text("Plan").tag(CreationKind.plan)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("creation.kind")
                }
                if kind == .plan {
                    PlanEditorFields(draft: $planDraft, focus: $planFocus)
                } else {
                    taskFields
                }
                if let error = taskStore.errorMessage {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .onChange(of: kind) { _, _ in
                focusedField = nil
                planFocus = nil
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focusedField != nil || planFocus != nil {
                    KeyboardDismissBar {
                        focusedField = nil
                        planFocus = nil
                    }
                }
            }
            .navigationTitle(kind == .plan ? "New Plan" : (task == nil ? "New Task" : "Task Details"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if hasChanges { confirmingDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(task == nil ? "Add" : "Save", action: save)
                        .disabled((kind == .plan ? planDraft.title : title).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier(kind == .plan ? "plan.save" : "task.save")
                }
            }
            .navigationDestination(isPresented: $isCreatingGroup) {
                NewGroupEditorView(groups: editorGroups, name: $groupName) { name in
                    guard let group = onCreateGroup(name) else { return false }
                    editorGroups.append(group)
                    groupID = group.id
                    return true
                }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if taskStore.isSampleData {
                #if DEBUG
                permissionDenied = ProcessInfo.processInfo.arguments.contains("-test-notifications-denied")
                #endif
                return
            }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard !Task.isCancelled else { return }
            permissionDenied = settings.authorizationStatus == .denied
        }
        .modifier(ReminderPresentation())
        .protectDraft(hasChanges || (isCreatingGroup && !groupName.isEmpty), confirming: $confirmingDiscard) {
            dismiss()
        }
    }

    @ViewBuilder
    private var taskFields: some View {
        Section("Task") {
            TextField("Title", text: $title)
                .textInputAutocapitalization(.sentences)
                .focused($focusedField, equals: .title)
                .submitLabel(.done)
                .onSubmit { focusedField = nil }
                .accessibilityIdentifier("task.title")
            if let plan {
                LabeledContent("Plan", value: plan.title)
            } else {
                Picker("Group", selection: groupChoice) {
                    Text("General").tag(GroupChoice.general)
                    ForEach(editorGroups) { group in
                        Text(group.name).tag(GroupChoice.existing(group.id))
                    }
                    Divider()
                    Label("New group", systemImage: "plus").tag(GroupChoice.create)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("task.group")
            }
        }
        Section("Description") {
            TextEditor(text: $description).frame(minHeight: 90)
                .focused($focusedField, equals: .description)
                .accessibilityLabel("Description")
                .accessibilityIdentifier("task.description")
        }
        if workflow.isEnabled {
            Section {
                TaskProgressSlider(markerID: $progressMarkerID, labels: workflow.markers)
            } header: { Text("Progress") }
              footer: { Text("Progress labels don’t complete a task. Use its completion circle when it’s done.") }
        }
        Section("Notifications") {
            ReminderScheduleFields(reminder: $reminder)
            if let task, !task.isCompleted, task.reminder.isEnabled,
               reminder == task.reminder, title == task.title,
               let issue = taskStore.reminderIssues[task.id] ?? (permissionDenied ? .denied : nil) {
                ReminderIssueView(issue: issue, task: task)
            } else if task?.isCompleted != true && reminder.isEnabled && permissionDenied {
                Text("Notifications are off for Planning. Enable them in Settings, then save this task to apply its reminder.")
                    .font(.footnote)
                    .accessibilityIdentifier("reminder.saveHint")
                OpenNotificationSettingsButton()
            }
        }
        if task != nil {
            Section {
                if let onArchive {
                    Button("Archive", systemImage: "archivebox") {
                        if onArchive() { dismiss() }
                    }
                    .disabled(hasChanges)
                }
                if let onRequestCopy {
                    Button("Copy", systemImage: "doc.on.doc") {
                        onRequestCopy()
                        dismiss()
                    }
                    .disabled(hasChanges)
                }
                Button("Delete", role: .destructive) {
                    onRequestDelete?()
                    dismiss()
                }
                .disabled(hasChanges)
            } footer: {
                if hasChanges { Text("Save or cancel your edits before copying, archiving, or removing this task.") }
            }
        }
    }

    private func save() {
        if kind == .plan {
            if let plan = taskStore.createPlan(title: planDraft.title, description: planDraft.description, workflow: planDraft.workflow) {
                onPlanCreated?(plan)
                dismiss()
            }
        } else {
            let progressID = workflow.isEnabled ? resolvedProgressMarkerID : nil
            if onSave(title, description, groupID, reminder, progressID) { dismiss() }
        }
    }

    private var groupChoice: Binding<GroupChoice> {
        Binding(get: {
            if let groupID, editorGroups.contains(where: { $0.id == groupID }) {
                return .existing(groupID)
            }
            return .general
        }, set: { choice in
            focusedField = nil
            switch choice {
            case .general: groupID = nil
            case .existing(let id): groupID = id
            case .create:
                groupName = ""
                isCreatingGroup = true
            }
        })
    }

    private var hasChanges: Bool {
        let task = initial
        let progressChanged = workflow.isEnabled &&
            resolvedProgressMarkerID != resolvedMarkerID(task.progressMarkerID)
        return !planDraft.title.isEmpty || !planDraft.description.isEmpty ||
            planDraft.workflow != ProgressConfiguration(isEnabled: true) ||
            title != task.title || description != task.description || groupID != task.groupID || reminder != task.reminder || progressChanged
    }

    /// Match the slider's fallback without discarding hidden metadata when disabled.
    private var workflow: ProgressConfiguration { plan?.workflow ?? taskStore.progressConfiguration }

    private var resolvedProgressMarkerID: UUID { resolvedMarkerID(progressMarkerID) }

    private func resolvedMarkerID(_ id: UUID?) -> UUID {
        workflow.markers.first { $0.id == id }?.id ?? workflow.markers[0].id
    }

}

struct KeyboardDismissButton: View {
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            Image(systemName: "keyboard.chevron.compact.down")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Dismiss keyboard")
        .accessibilityIdentifier("keyboard.dismiss")
    }
}

/// A stable footer avoids SwiftUI's invalid input-accessory sizing on current iOS.
/// The form's keyboard safe area keeps the same dismiss control above the keyboard.
struct KeyboardDismissBar: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Spacer()
            KeyboardDismissButton(onDismiss: onDismiss)
                .modifier(FloatingControlSurface(shape: Circle(), interactive: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }
}

private struct NewGroupEditorView: View {
    let groups: [TaskGroup]
    @Binding var name: String
    let onCreate: (String) -> Bool
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var discard = false
    @State private var saveError: String?
    @FocusState private var isNameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDuplicate: Bool {
        groups.contains { $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame }
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.sentences)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit { isNameFocused = false }
                    .accessibilityIdentifier("group.name")
            } footer: {
                if isDuplicate { Text("A group with this name already exists.") }
            }
            if let saveError { Section { Text(saveError).foregroundStyle(.red) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isNameFocused {
                KeyboardDismissBar { isNameFocused = false }
            }
        }
        .navigationBarBackButtonHidden()
        .navigationTitle("New group")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if name.isEmpty { dismiss() } else { discard = true }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Create") {
                    if onCreate(trimmedName) { dismiss() }
                    else { saveError = taskStore.errorMessage ?? "This group couldn’t be created. Please try again." }
                }
                .disabled(trimmedName.isEmpty || isDuplicate)
                .accessibilityIdentifier("group.create")
            }
        }
        .task { isNameFocused = true }
        .onChange(of: name) { _, _ in saveError = nil }
        .discardConfirmation($discard) { dismiss() }
    }
}

extension View {
    func discardConfirmation(_ showing: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        alert("Discard changes?", isPresented: showing) {
            Button("Keep Editing", role: .cancel) {}
            Button("Discard Changes", role: .destructive, action: discard)
        }
    }

    func protectDraft(_ changed: Bool, confirming: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        background(SheetDismissalObserver(changed: changed) { confirming.wrappedValue = true })
            .discardConfirmation(confirming, discard: discard)
    }
}

/// SwiftUI can block a swipe on iOS 17, but UIKit also reports the attempted
/// dismissal. Preserve the hosting controller's other presentation callbacks.
private struct SheetDismissalObserver: UIViewControllerRepresentable {
    let changed: Bool
    let attempted: () -> Void

    func makeUIViewController(context: Context) -> Observer { Observer() }

    func updateUIViewController(_ view: Observer, context: Context) {
        view.changed = changed
        view.attempted = attempted
        view.install()
    }

    final class Observer: UIViewController, UIAdaptivePresentationControllerDelegate {
        var changed = false
        var attempted: () -> Void = {}
        weak var previous: UIAdaptivePresentationControllerDelegate?

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            install()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            var ancestor = parent
            while let controller = ancestor {
                if controller.presentingViewController != nil, let presentation = controller.presentationController {
                    if presentation.delegate !== self {
                        previous = presentation.delegate
                        presentation.delegate = self
                    }
                    return
                }
                ancestor = controller.parent
            }
        }

        func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
            !changed && (previous?.presentationControllerShouldDismiss?(presentationController) ?? true)
        }

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            if changed { attempted() }
            else { previous?.presentationControllerDidAttemptToDismiss?(presentationController) }
        }

        override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || previous?.responds(to: selector) == true
        }

        override func forwardingTarget(for selector: Selector!) -> Any? {
            previous?.responds(to: selector) == true ? previous : super.forwardingTarget(for: selector)
        }
    }
}
