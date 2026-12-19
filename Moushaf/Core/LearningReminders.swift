import Foundation
import UserNotifications

enum LearningReminders {
    static func activate() async throws->Bool { try await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]) }
    static func replan(configuration:LearningConfiguration,overrides:[String:LearningDayType],clock:LearningClock) async {
        let center=UNUserNotificationCenter.current()
        let settings=await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let pending=await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers:pending.filter {$0.identifier.hasPrefix("tilawa-programme-")}.map(\.identifier))
        for offset in 0..<30 {
            let date=clock.adding(offset,to:clock.now())
            let components=clock.calendar.dateComponents([.year,.month,.day],from:date)
            let key="\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
            let type=overrides[key] ?? configuration.dayType
            guard configuration.weekdays.contains(clock.calendar.component(.weekday,from:date)),let day=configuration.days?[type.rawValue],let hour=day.reminderHour,let minute=day.reminderMinute else { continue }
            var trigger=components;trigger.hour=hour;trigger.minute=minute
            guard let fire=clock.calendar.date(from:trigger),fire>clock.now() else { continue }
            let content=UNMutableNotificationContent();content.title="Mon programme Tilawa";content.body="Votre séance est disponible. Adaptez sa durée à votre journée.";content.sound = .default
            let request=UNNotificationRequest(identifier:"tilawa-programme-"+key,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:trigger,repeats:false))
            try? await center.add(request)
        }
    }
}
