import SwiftData
import SwiftUI
import UserNotifications

@main
struct FitAppApp: App {
    private let container: ModelContainer
    private let notifications = NotificationPresenter()

    init() {
        // Lu avant la création du chrono partagé : un test ne doit pas hériter du repos du précédent.
        if Self.isUITest {
            for key in ["restState", "equipment", "missedDismissed", "cycleSeen", "lastBackup", "backupEvery",
                        "healthWrites", "usualMinutes",
                        ExternalBackup.folderKey, ExternalBackup.nameKey, ExternalBackup.dateKey, ExternalBackup.errorKey] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            try? FileManager.default.removeItem(at: DataFolder.url)
        }
        do {
            container = try Store.makeContainer(inMemory: Self.isUITest)
            try Store.seedIfNeeded(container.mainContext)
        } catch {
            // Mieux vaut s'arrêter que repartir sur une base vide et perdre l'historique.
            fatalError("Base de données illisible : \(error)")
        }
        UNUserNotificationCenter.current().delegate = notifications
    }

    /// Les tests d'interface partent d'une base vide, en mémoire.
    private static var isUITest: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uitest")
        #else
        false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}

/// Sans délégué, iOS n'affiche pas les notifications quand l'app est au premier plan.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
