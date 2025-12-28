import Foundation
import UserNotifications

/// Manages the daily wind-down reminder notification 3 hours before sleep time
class WindDownNotificationManager {
    static let shared = WindDownNotificationManager()

    private let notificationIdentifier = "wind-down-reminder"
    private let sleepSettings = SleepSettings.shared

    private init() {}

    // MARK: - Wind-Down Messages

    private let windDownMessages = [
        "Time to dim the lights 💡 Your body needs darkness to produce melatonin!",
        "3 hours to bedtime! 🌙 Switch to lamps and put away the snacks!",
        "Wind-down mode activated! 🧘 Dim lights, no more food, relax time.",
        "Your future rested self says: turn off bright lights now! 💤",
        "Your future rested self says: let's get prepared for bed! 🛏️",
        "Evening reminder: Dim those lights and close the kitchen! 🌃",
        "Sleep prep starts now! 🛏️ Less light, no late snacks.",
        "Time to create that cozy, dim atmosphere for better sleep! ✨",
        "Pro tip: Dim lights + no eating = amazing sleep tonight! 🌟",
        "Your circadian rhythm called: please dim the lights! 🌜",
        // "2-3 hours before bed = golden wind-down time! Start now 🍃",
    ]

    /// Schedule (or reschedule) the daily wind-down notification
    func scheduleNotification() {
        // Cancel any existing notification first
        cancelNotification()

        guard sleepSettings.windDownReminderEnabled else { return }

        let center = UNUserNotificationCenter.current()

        // Request authorization
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }

            // Calculate 3 hours before optimal sleep time
            let calendar = Calendar.current
            let sleepComponents = calendar.dateComponents([.hour, .minute], from: self.sleepSettings.optimalSleepTime)

            guard let sleepHour = sleepComponents.hour,
                  let sleepMinute = sleepComponents.minute else { return }

            // Calculate the reminder time (3 hours before)
            var reminderHour = sleepHour - 3
            if reminderHour < 0 {
                reminderHour += 24
            }

            // Create daily trigger at reminder time
            var dateComponents = DateComponents()
            dateComponents.hour = reminderHour
            dateComponents.minute = sleepMinute

            let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)

            // Create notification content with random message
            let content = UNMutableNotificationContent()
            content.title = "Wind Down Time 🌙"
            content.body = self.windDownMessages.randomElement() ?? self.windDownMessages[0]
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: self.notificationIdentifier,
                content: content,
                trigger: trigger
            )

            center.add(request) { error in
                if let error = error {
                    print("Error scheduling wind-down notification: \(error.localizedDescription)")
                }
            }
        }
    }

    /// Cancel the wind-down notification
    func cancelNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [notificationIdentifier]
        )
    }

    /// Update notification based on current settings
    func updateNotification() {
        if sleepSettings.windDownReminderEnabled {
            scheduleNotification()
        } else {
            cancelNotification()
        }
    }
}
