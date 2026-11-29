import SwiftUI
import UIKit

struct PlanningRootView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var reminders: ReminderNavigation
    @State private var openingTaskID: UUID?
    @State private var selectedTab: PlanningTab = .active
    @StateObject private var navigation = FloatingNavigationController()
    @State private var isAddingTask = false
    @State private var isAddingPlan = false
    @State private var feedbackSequence: UInt64 = 0
    @State private var hasInitializedScroll = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    PlanningPageHeader(tab: selectedTab, isCompact: navigation.isHeaderCompact,
                                       onAdd: { isAddingTask = true }, onAddPlan: { isAddingPlan = true })
                    .disabled(taskStore.hasLoadFailure)
                    .onTapGesture {
                        if selectedTab == .active && taskStore.standaloneTasks.isEmpty && taskStore.plans.isEmpty && !taskStore.hasLoadFailure {
                            isAddingTask = true
                        }
                    }
                    if let id = taskStore.reminderNoticeID, let issue = taskStore.reminderIssues[id],
                       let task = taskStore.tasks.first(where: { $0.id == id }) {
                        ReminderIssueView(issue: issue, task: task, dismiss: { taskStore.reminderNoticeID = nil })
                            .padding(.horizontal, 16)
                    }
                    if !taskStore.hasLoadFailure, let message = taskStore.errorMessage {
                        HStack(alignment: .top) {
                            Text(message).font(.footnote).fixedSize(horizontal: false, vertical: true).accessibilityLabel(message)
                            Spacer(minLength: 8)
                            Button {
                                taskStore.dismissError()
                            } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                            .accessibilityLabel("Dismiss message")
                        }
                        .padding(.horizontal, 16)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .accessibilityIdentifier("task.error")
                    }
                }
                .background(pageBackground)
                .overlay(alignment: .bottom) {
                    HeaderScrollEdge(background: pageBackground)
                        .frame(height: 24)
                        .offset(y: 24)
                        .opacity(navigation.isHeaderCompact ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .zIndex(1)
                TabView(selection: $selectedTab) {
                    ForEach(PlanningTab.allCases) { tab in
                        tabContent(for: tab)
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                            .tag(tab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(pageBackground)
            .toolbar(.hidden, for: .navigationBar)
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            guard !hasInitializedScroll else { return }
            hasInitializedScroll = true
            navigation.updateScrollOffset(0)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            taskStore.releasePresentationCaches()
        }
        .onChange(of: taskStore.standaloneTasks.isEmpty && taskStore.plans.isEmpty) { _, isEmpty in
            if selectedTab == .active && isEmpty { navigation.reset(); navigation.updateScrollOffset(0) }
        }
        .onChange(of: taskStore.hasLoadFailure) { _, failed in
            if !failed { openReminderIfReady() }
        }
        .sheet(isPresented: $isAddingPlan) {
            NewPlanEditor()
        }
        .onChange(of: reminders.readyTaskID, initial: true) { _, _ in openReminderIfReady() }
        .onChange(of: preferences.keepNavigationExpanded) { _, _ in navigation.expand() }
        .onReceive(taskStore.$feedbackMessage) { message in
            if let message {
                feedbackSequence &+= 1
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
        .task(id: feedbackSequence) {
            guard let message = taskStore.feedbackMessage else { return }
            do { try await Task.sleep(for: .seconds(voiceOverEnabled ? 6 : 3)) }
            catch { return }
            guard !Task.isCancelled, taskStore.feedbackMessage == message else { return }
            taskStore.feedbackMessage = nil
        }
        // Anchor navigation to the window-sized stack, independently of page layout.
        .overlay(alignment: .bottom) {
            VStack(spacing: 12) {
                if !taskStore.hasLoadFailure, taskStore.errorMessage == nil, let message = taskStore.feedbackMessage {
                    Button { taskStore.feedbackMessage = nil } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark")
                            Text(message).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "xmark").font(.caption).accessibilityHidden(true)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 16).padding(.vertical, 4)
                        .modifier(FloatingControlSurface(shape: RoundedRectangle(cornerRadius: 14), interactive: true))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(message)
                    .accessibilityHint("Dismiss status message")
                    .accessibilityIdentifier("task.feedback")
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                }
                FloatingNavigationBar(selectedTab: selectedTab,
                                      isCollapsed: navigation.isCollapsed && !voiceOverEnabled && !preferences.keepNavigationExpanded,
                                      onSelect: selectTab,
                                      onExpand: { navigation.expand() })
                    .padding(.horizontal, 16)
                    .transaction { $0.animation = nil }
            }
            .padding(.bottom, 8)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: taskStore.feedbackMessage != nil)
        }
    }

    @ViewBuilder
    private func tabContent(for tab: PlanningTab) -> some View {
        if taskStore.hasLoadFailure && tab != .settings {
            ContentUnavailableView {
                Label("Couldn’t Load Plans", systemImage: "exclamationmark.triangle")
            } description: {
                Text(taskStore.errorMessage ?? "Your saved file has been left untouched.")
            } actions: {
                Button("Try Again") { taskStore.reload() }.buttonStyle(.bordered)
            }
        } else {
            switch tab {
            case .active, .completed:
                TaskListView(tab: tab, openingTaskID: $openingTaskID, isAddingTask: tab == .active ? $isAddingTask : .constant(false), onScrollOffset: { reportScroll($0, from: tab) }, onTaskCreated: { selectTab(.active) })
            case .archived:
                ArchiveView(openingTaskID: $openingTaskID, onScrollOffset: { reportScroll($0, from: .archived) }, onTaskCreated: { selectTab(.active) })
            case .settings:
                AppSettingsView(onScrollOffset: { reportScroll($0, from: .settings) })
            }
        }
    }

    private var pageBackground: Color {
        Color(uiColor: selectedTab == .settings ? .systemGroupedBackground : .systemBackground)
    }

    private func reportScroll(_ offset: CGFloat, from tab: PlanningTab) {
        guard tab == selectedTab else { return }
        guard tab != .active || !taskStore.standaloneTasks.isEmpty || !taskStore.plans.isEmpty else { return }
        navigation.updateScrollOffset(offset)
    }

    private func openReminderIfReady() {
        guard let id = reminders.readyTaskID, !taskStore.hasLoadFailure else { return }
        reminders.pendingTaskID = nil
        guard let task = taskStore.tasks.first(where: { $0.id == id }) else {
            taskStore.feedbackMessage = "This task is no longer available."
            return
        }
        selectTab(task.isArchived ? .archived : (task.isCompleted ? .completed : .active))
        openingTaskID = id
    }

    private func selectTab(_ tab: PlanningTab) {
        guard tab != selectedTab else { return }
        navigation.select(tab)
        selectedTab = tab
    }
}

private struct PlanningPageHeader: View {
    let tab: PlanningTab
    let isCompact: Bool
    let onAdd: () -> Void
    let onAddPlan: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .largeTitle) private var expandedHeight = 52
    @ScaledMetric(relativeTo: .headline) private var compactHeight = 44

    var body: some View {
        ZStack(alignment: isCompact ? .center : .leading) {
            if isCompact {
                title.font(.headline).transition(.opacity)
            } else {
                title.font(.largeTitle.bold()).transition(.opacity)
            }
        }
        .padding(.leading, isCompact && tab == .active ? 96 : 0)
        .padding(.trailing, tab == .active ? 96 : 0)
        .frame(maxWidth: .infinity, minHeight: isCompact ? compactHeight : expandedHeight,
               alignment: isCompact ? .center : .leading)
        .overlay(alignment: .trailing) {
            if tab == .active {
                HStack(spacing: 6) {
                    addButton("New plan", icon: "folder.badge.plus", id: "plan.add", action: onAddPlan)
                    addButton("Add task", icon: "plus", id: "task.add", action: onAdd)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background {
            if isCompact && tab != .settings && !reduceTransparency && contrast != .increased {
                Rectangle().fill(.regularMaterial)
            } else {
                Color(uiColor: tab == .settings ? .systemGroupedBackground : .systemBackground)
            }
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.22), value: isCompact)
    }

    private func addButton(_ label: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title2.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(FloatingControlSurface(shape: Circle(), interactive: true))
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private var title: some View {
        Text(tab.title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("page.title")
    }
}

/// A small, static material surface feathers moving content into the header.
/// It does not blur or snapshot the full list, and never intercepts touches.
private struct HeaderScrollEdge: View {
    let background: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if reduceTransparency || contrast == .increased {
            background
        } else {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom))
                background
                    .mask(LinearGradient(stops: [
                        .init(color: .white, location: 0),
                        .init(color: .white.opacity(0.85), location: 0.2),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom))
            }
        }
    }
}
