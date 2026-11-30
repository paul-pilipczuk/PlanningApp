# Planning

A small, fully offline planning app for iPhone, built in SwiftUI.

Planning is a learning project with a practical goal: create a calm, low-friction task experience that works well for people with different levels of technical confidence and different ways of interacting with their phone. It favors obvious actions, familiar system controls, readable dark-mode presentation, and device-local privacy over feature density.

## Product principles

- **Make the next action obvious.** Blank space on Active opens creation, the completion circle changes task status, and task text opens details. Trailing controls expose details and task actions.
- **Keep the interface small.** The main screen focuses on the user’s current plans rather than menus, accounts, or configuration.
- **Use familiar iOS patterns.** Sheets, buttons, menus, date pickers, and system icons make the experience easier to learn.
- **Respect attention.** Reminders are opt-in, local to the device, and can repeat only until the task is finished.
- **Respect privacy.** There is no account, network connection, analytics service, cloud sync, or remote notification server.
- **Stay lightweight and smooth.** Treat CPU, memory, and interaction cost as development requirements as features grow. Measure changes and test older supported iPhones, including Low Power Mode comparisons; see [performance guidance](docs/PERFORMANCE.md).
- **Build accessibly by default.** The app uses SwiftUI system controls, clear action labels for assistive technologies, large row-level actions, and system text styles that respond to the user’s preferred text size.

This does not claim to solve every accessibility need. It is a foundation intended to be tested with real people and improved iteratively.

## Current experience

| Action | Result |
| --- | --- |
| Tap Add or a blank area on Active | Opens the creation sheet on **Task**, with **Plan** available beside it |
| Enter a task title, optional group and description, then tap **Add** | Saves a task on the device |
| Tap a task’s completion circle | Marks it complete or incomplete |
| Tap task text | Opens task details without changing completion |
| Hold a task without moving, or choose Edit from its ellipsis menu | Opens task details, including description, group, and reminders |
| Swipe left on an active task | Reveals a Delete button |
| Swipe left on a plan | Reveals Delete. Confirm to remove the plan and keep its tasks as standalone tasks |
| Remove a completed task | Offers Archive or confirmed permanent deletion |
| Copy a completed or archived task | Opens a prefilled new task; Add selects Active and Cancel retains the original page/scroll |
| Restore an archived task | Returns it to Completed without restarting reminders |
| Hold Active task text, then drag | Lifts the task and previews its new position |
| Enable notifications | Chooses daily or weekly frequency, weekday for weekly reminders, time, and whether to repeat until completion |

When Active is empty, tapping its heading also opens creation. The Task and Plan options retain their own drafts while you switch between them. Inside a plan, Add creates a task for that plan.

Swiping down or choosing Cancel with a changed task or label draft offers Keep Editing and Discard Changes. Group and label names are edited within the same navigation stack.

In the task editor, Title’s **Done** key dismisses the keyboard without saving. The keyboard-down control above the keyboard also dismisses it while editing a multiline description. Choose **New group** inside the Group selector to create and select a group; cancelling that form preserves the previous selection. Groups are saved immediately, so cancelling the task does not remove a newly created group.

The floating bottom bar has four destinations: **Active**, **Completed**, **Archived**, and **Settings**. Active shows grouped unfinished plans; Completed shows finished plans with a checkmark, strikethrough text and an ellipsis menu for Edit, Copy, Archive, and Delete. Archived holds completed tasks you choose to keep, with saved details, restoration to Completed, Copy into a prefilled new task, and confirmed permanent deletion.

Scrolling down through Active, Completed, Archived, or Settings collapses the bar into a circle at the bottom left. Tap the circle or scroll back to the top to reveal the tabs. Each tab remembers its scroll position when you switch away and return. The bar overlays the list without changing its viewport; end padding lets the last task scroll above it. The bar stays anchored while switching tabs, and the selection highlight slides between destinations.

On iOS 26, the navigation bar, Add button, keyboard-dismiss button and floating status control use regular system Liquid Glass. On versions that offer Clear and Tinted, choose the look in iPhone Settings under Display & Brightness → Liquid Glass. Reduce Transparency and Increase Contrast use solid control backgrounds. Earlier supported iOS versions use a system material.

Large page headings transition to compact titles after scrolling and return to their large size near the top. The circular Add button stays aligned with Active in both sizes. Each heading blends into its page background with a soft fade beneath compact titles.

Collapse requires actual scrollable content. A short Completed list or Settings page can fit entirely on screen and keep the bar expanded. Archived uses the same scrolling and compact-heading behavior as the other pages. The Demo scheme includes enough completed tasks to exercise scrolling.

Settings offers **System**, **Light**, and **Dark** appearance, **Keep navigation expanded**, **Haptic feedback**, notification permission status, and version/build information. New installations follow the iPhone’s appearance. Explicit choices apply to sheets and navigation and survive relaunch. The app retains its rounded task rows and familiar system controls in both appearances.

Task progress is optional and starts disabled. Enable **Task progress** in Settings to expand **To do** and **In progress**. **Edit labels** supports adding, renaming, removing, and reordering labels. The saved order applies within every Active task group, including General; the first label starts new tasks. Keep at least one label. Removing a used label moves its tasks to the first remaining label after Save. Dismissal asks before discarding draft changes.

Task cards with progress enabled show a bar and their current stage name. The bar fills when you complete the task. Task details use a stepped slider between labels. Dragging into another progress subgroup changes the task’s label; dragging within a subgroup keeps manual order. Subgroups are lightly indented within each task group. Dropping onto another task-group heading preserves progress, while dropping into its progress subgroup applies that label. Empty groups and General can receive tasks. Transfers apply together on release to keep drop targets steady. The completion circle marks work complete independently of the stage. Disabling progress hides the controls and retains assignments for later use. Copy starts a new task at the starting label; completion/archive/restore retain the original task’s marker.

Empty group and progress drop areas share a standard task card's minimum height and text-size scaling, making the full destination easier to reach. Populated headings remain compact. Drag-preview movement updates its own view while actual ordering and destination changes still update the task list.

Successful archive/restore/delete actions show a short status message above navigation, clearing after three seconds (six with VoiceOver). Tap it to dismiss sooner. Save errors remain visible and wrap fully. Messages do not shift the page header or navigation.

Swipe vertically on a task to scroll. Hold Active task text before dragging to reorder or transfer it. The ellipsis menu also offers Move up and Move down within the current group and stage. At accessibility text sizes, the task title gets the full width above the row controls.

Completing a task moves it to Completed; marking it active returns it to its group. Completing a task cancels its pending reminder. Marking it incomplete schedules the reminder again if it remains enabled.

## Privacy and reminders

Task data, archives, progress labels, and assignments are stored together locally as a versioned JSON snapshot in the app’s Application Support directory. Older supported snapshots migrate when saved. Load failures protect the existing file; failed saves leave the saved tasks unchanged. The app does not send task content off the phone.

Reminders use `UNUserNotificationCenter`, Apple’s local-notification API. When notifications are enabled for a task, iOS asks for permission. A daily reminder repeats each day at the selected time; a weekly reminder repeats on the chosen weekday and time. If **Repeat until done** is turned off, only the next matching notification is scheduled.

A failed reminder leaves the task saved. Its Retry action survives relaunch. If a new or changed reminder needs permission, choose Open Settings, then save the task to apply the reminder. Tapping a delivered reminder opens its task once any existing editor is closed.

Because notifications are local, test them on a physical iPhone as well as the Simulator. Delivery timing and notification permission are ultimately controlled by iOS.

## Requirements

- macOS with Xcode 26 or later (for the guarded Liquid Glass implementation)
- iOS 17 or later
- An Apple Account in Xcode to run on a personal device

No third-party packages or backend services are required.

## Run locally

1. Open `PlanningApp.xcodeproj` in Xcode.
2. Select the **PlanningApp** scheme.
3. Choose an iPhone Simulator or a connected iPhone.
4. Click **Run** (▶).

For a physical iPhone, open the target’s **Signing & Capabilities** tab, select your Team, and keep **Automatically manage signing** enabled. If iOS prompts you, trust the Mac and enable Developer Mode under **Settings → Privacy & Security → Developer Mode**.

## Project structure

```text
PlanningApp/
├── Models/
│   ├── AppPreferences.swift           # Persisted app preferences
│   ├── AppAppearance.swift            # System, Light, and Dark preferences
│   ├── FloatingNavigationState.swift  # Tabs and scroll-collapse rules
│   ├── TaskItem.swift                 # Task, group, and reminder data
│   └── TaskProgress.swift             # Ordered progress labels and their configuration
├── Services/
│   ├── NotificationManager.swift      # Local notification scheduling
│   ├── SampleTaskData.swift           # Bundled demonstration data
│   └── TaskStore.swift                # On-device JSON persistence
├── Views/
│   ├── AddTaskView.swift              # TaskEditorView for add, edit and copy, plus New group
│   ├── PlanningRootView.swift         # Four-tab app shell
│   ├── FloatingNavigationBar.swift    # Expanding floating navigation
│   ├── ArchiveView.swift              # Archived task list and read-only details
│   ├── AppSettingsView.swift          # Appearance, interaction, permissions, and About
│   ├── NotificationSettingsView.swift # ReminderScheduleFields used in the task editor
│   ├── TaskProgressSettingsView.swift # Label editors, task slider and card indicator
│   ├── TaskRemovalButton.swift        # Revealed Delete and Remove actions
│   ├── TaskScrollObserver.swift       # iOS 17+ scroll reporting
│   └── TaskListView.swift             # Active and completed lists
├── Resources/
│   └── SampleTasks.json               # Active, completed, and archived samples
└── PlanningApp.swift                   # App entry point
```

Start at `PlanningRootView` to trace a destination. Task renaming and reminder editing both run through `TaskEditorView`. The standalone `RenameTaskView` and `NotificationSettingsView` have no callers in the current app.

### Try the sample tasks

Select the shared **PlanningApp Demo** scheme in Xcode and Run. It uses `-sample-data` in Debug to load 24 active, 24 completed, and 12 archived tasks across named groups and General. You can edit, complete, delete, and reorder them freely. Demo task changes are memory-only and reset on relaunch; saved task files and real reminders are untouched. Select **PlanningApp** to return to your saved plans. Appearance is a persistent app preference in either scheme.

### Run automated checks

Both shared schemes include unit and UI test targets. Run Product → Test in Xcode, or:

```bash
xcodebuild test -project PlanningApp.xcodeproj -scheme PlanningApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```

Use a simulator name installed on your Mac. [The 0.6.3 release notes](docs/RELEASE_0.6.md#v0-6-3) record shipped behavior, validation evidence, and device checks.

See [performance notes and the phone comparison steps](docs/PERFORMANCE.md) for the separate optimization follow-up.

Additional project documents:

- Release history lives in one document per minor series: [0.4](docs/RELEASE_0.4.md), [0.5](docs/RELEASE_0.5.md), and [0.6](docs/RELEASE_0.6.md). Each patch has its own version section; add future patch notes to the matching series document.

- [Interface conventions](docs/UX_CONVENTIONS.md) define action wording, text layout, and shared page behavior.
- [The 0.6.2 interface review](docs/UI_DESIGN_REVIEW.md) maps the live screens and records proposed patch changes with simulator evidence and Apple design guidance.

- `TESTINGMETHODOLOGY.md` defines the tests-first, TDD, BDD, and release-validation approach.
- `InternalDocs/IMPLEMENTATION_PLAN.md` explains the original intentionally lean scope.
- `InternalDocs/SWIFT_CONCEPTS.md` links key SwiftUI concepts to concrete files and lines of code.
- `InternalDocs/` is local-only working documentation and is intentionally excluded from Git.

## Architecture

The app deliberately keeps its architecture simple:

- `TaskItem` and `ReminderSettings` are small `Codable` value types.
- `TaskStore` is the single observable source of task state. It loads data when the app starts and saves after each user change.
- SwiftUI views receive the store through `@EnvironmentObject` and keep sheet presentation state locally with `@State`.
- `NotificationManager` owns notification permission, scheduling, and cancellation, keeping platform APIs out of the views.

The app defaults to the system appearance and stores appearance and interaction preferences in a typed `AppPreferences` owner backed by UserDefaults; the root applies `preferredColorScheme` across the app. It is intentionally a focused iPhone experience rather than a broad, multi-platform product.

## UX and accessibility checklist

The current implementation is designed around these baseline checks:

- A first-time user sees a clear empty state and an instruction for adding a task.
- The leading circle changes completion. Task text opens details. The trailing ellipsis offers task actions.
- Each task action has an accessibility label, including the completion area and task-action menu.
- System controls and font styles support Dynamic Type. At accessibility text sizes the bottom bar uses icons with full VoiceOver labels and the system large-content viewer.
- The navigation circle is 60 points wide; tab targets are at least 44 points. VoiceOver keeps the bar expanded.
- Reduce Motion uses a short transition for navigation; Reduce Transparency uses an opaque bar surface.
- Notification permission is only requested after someone explicitly enables notifications for a task.
- Completion and reminder changes are reversible: a completed task can be marked incomplete, and a reminder can be disabled. Deletion requires confirmation.

Before calling this production-ready, test it with VoiceOver, larger accessibility text sizes, Reduce Motion, different device sizes, and people who are unfamiliar with the app. Real usability feedback should determine the next iteration.

## Learning goals

The code intentionally leaves room for exploration rather than hiding everything behind frameworks. Good next experiments include:

1. Add a due date to `TaskItem`.
2. Support task filters without losing the simple default screen.
3. Extend the existing persistence and reminder tests as behavior changes.
4. Test and improve VoiceOver focus order and extra-large Dynamic Type layouts.

## Working with Git

The repository keeps source code, the Xcode project, shared schemes, and project documentation. It intentionally ignores `InternalDocs/`, local Xcode user data, and build artifacts.

Use Conventional Commits in the form `type(scope): short imperative description`. Keep each commit focused on one change:

```text
feat(app): create initial SwiftUI planning app
feat(tasks): add task deletion flow
fix(a11y): improve VoiceOver task actions
feat(reminders): add weekly task reminders
```

For release work, start from current main and name the branch `<version>-<short-description>`:

```bash
git switch main
git pull --ff-only origin main
git switch -c 0.6.0-task-usability
```

Keep focused commits throughout implementation. Use `<version>: <title>` for the PR title, review the full pushed diff and behavioral regressions, then squash-merge with a Conventional Commit subject and delete the source branch. Preserve owner-requested local testing holds and unrelated Xcode user state.

## Status

This is an early, usable foundation—not a finished production app. Bugs, rough edges, and incomplete accessibility coverage are expected at this stage and are useful signals for the next learning-focused iteration.
