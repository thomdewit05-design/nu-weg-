import BackgroundTasks
import Foundation

/// Ververst reistijd en weer op de achtergrond (`BGAppRefreshTask`).
/// iOS bepaalt zelf wanneer de taak draait; de meldingen staan daarom altijd op de laatste schatting.
enum BackgroundRefresh {
    /// Plant de volgende keer: 2 uur en 45 minuten voor het eerstvolgende vertrek.
    static func schedule(after date: Date?) {
        let request = BGAppRefreshTaskRequest(identifier: AppConfig.refreshTaskID)
        // Zonder aanstaand vertrek: over 6 uur nog eens kijken (herhalingen, agenda).
        request.earliestBeginDate = date ?? Date().addingTimeInterval(6 * 3600)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: AppConfig.refreshTaskID)
        try? BGTaskScheduler.shared.submit(request)
    }
}
