import SwiftUI
import UserNotifications

@main
struct PlanningApp: App {
    @UIApplicationDelegateAdaptor(ReminderNavigation.self) private var reminders
    @StateObject private var taskStore = TaskStore()
    @StateObject private var preferences = AppPreferences()

    var body: some Scene {
        WindowGroup {
            PlanningRootView()
                .environmentObject(taskStore)
                .environmentObject(reminders)
                .environmentObject(preferences)
                .preferredColorScheme(preferences.appearance.colorScheme)
                #if DEBUG
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    // UI tests exercise a reminder arriving while a sample draft is open.
                    if taskStore.isSampleData, let raw = ProcessInfo.processInfo.environment["PLANNING_TEST_BACKGROUND_REMINDER_ID"],
                       let id = UUID(uuidString: raw) { reminders.open(id) }
                }
                #endif
        }
    }
}

/// Cold and warm notification responses use the same route. Keep the latest tap
/// until the user finishes any editor that was open when the app backgrounded.
@MainActor
final class ReminderNavigation: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var pendingTaskID: UUID?
    @Published var presentations: Set<UUID> = []
    var readyTaskID: UUID? { presentations.isEmpty ? pendingTaskID : nil }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func open(_ taskID: UUID) { pendingTaskID = taskID }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let raw = response.notification.request.content.userInfo["taskID"] as? String,
              let id = UUID(uuidString: raw) else { return }
        await open(id)
    }
}

struct ReminderPresentation: ViewModifier {
    @EnvironmentObject private var reminders: ReminderNavigation
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content.onAppear { reminders.presentations.insert(id) }
            .onDisappear { reminders.presentations.remove(id) }
    }
}
