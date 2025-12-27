import Foundation

/// Dynamic, time-aware greeting system for the sleep dashboard
struct SleepGreetings {

    // MARK: - Time Periods

    enum TimePeriod {
        case earlyMorning    // 5am - 9am
        case morning         // 9am - 12pm
        case afternoon       // 12pm - 5pm
        case evening         // 5pm - 8pm
        case night           // 8pm onwards
        case hourBeforeSleep // Within 1 hour of optimal sleep time
        case hourAfterWake   // Within 1 hour after optimal wake time
        case shouldBeSleeping // During sleep hours
    }

    // MARK: - Short, Punchy Greetings (2-4 words max!)

    static let earlyMorningGreetings = [
        "Rise & Shine ☀️",
        "Gm King/Queen 👑",
        "Morning, Champ! 🏆",
//        "New Day, Who Dis? 🌅",
        "Early Bird Mode 🐦",
        "Dawn Patrol! 🌄",
        "Fresh Start! ✨",
//        "Up & At 'Em! 💪",
        "Hello, Sunshine! 🌞",
        "Wakey Wakey! 🥚",
        "Coffee O'Clock ☕",
        "Morning Glory! 🌻",
//        "Bright Eyed! 👀",
        "Carpe Diem! 🌟",
    ]

    static let morningGreetings = [
//        "Good Morning! ☀️",
//        "Hey There! 👋",
        "Crushing It! 💪",
//        "Morning Mode 🚀",
//        "Let's Go! 🔥",
        "You Got This! ⭐",
        "Seize the Day! 🌟",
        "Carpe Diem! 🌟",
//        "Making Moves! 🎯",
//        "On Fire Today! 🔥",
        "Boss Mode! 😎",
//        "Killin' It! 💫",
//        "Stay Awesome! 🌈",
    ]

    static let afternoonGreetings = [
        "Good Afternoon! 🌤️",
        "Carpe Diem! 🌟",
        "Hey Superstar! ⭐",
//        "Afternoon Vibes 😎",
        "Still Going! 💪",
        "Halfway There! 🎯",
        "Keep Crushing! 🔥",
//        "You're Amazing! ✨",
        "Power Through! ⚡",
        "Stay Strong! 💫",
//        "Doing Great! 🌟",
//        "Keep It Up! 🚀",
//        "Winning! 🏆",
        "Afternoon slum? 🫠",
    ]

    static let eveningGreetings = [
        "Good Evening! 🌆",
        "Evening Mode 🌇",
        "Wind Down Time 🍃",
        "Chill Vibes 😌",
        "Almost There! 🌙",
        "Relax Mode 🧘",
        "Sunset Crew 🌅",
        "Day Well Spent ✨",
        "Ease Into Night 🌜",
        "Golden Hour ⭐",
        "Take It Easy 🎵",
        "Breathe Deep 💨",
    ]

    static let nightGreetings = [
        "Good Night 🌙",
        "Sleepy Time? 😴",
//        "Night Owl? 🦉",
        "Sleep Soon! 💤",
//        "Stars Are Out ⭐",
//        "Dream Time! 🌌",
        "I'll c u in bed ;)",
        "Rest Up! 🛏️",
        "Moon's Up! 🌕",
        "Cozy Time 🧸",
        "Sweet Dreams! 🌙",
        "Dim The Lights! 💡",
        "Final chug of water! 🍼"
//        "Pillow Call! 🛏️",
//        "Zzz Loading... 💤",
    ]

    static let hourBeforeSleepGreetings = [
        "Bedtime Soon! 🛏️",
        "I'll c u in bed ;)",
        "Wind Down! 🌙",
        "Almost Sleepy 😴",
        "Prep for Zzz 💤",
        "Dim the Lights! 💡",
        "Sleep Incoming! 🌜",
        "Pillow's Waiting 🛏️",
//        "T-Minus Sleep! 🚀",
//        "Pre-Sleep Mode 🌙",
        "Get Cozy! 🧸",
        "Relaxation Time 🍵",
        "Settle Down 🌿",
    ]

    static let hourAfterWakeGreetings = [
//        "You Made It! 🎉",
        "Awake Champion! 🏆",
//        "Morning Victory! 🥇",
        "Eat The Frog! 🐸",
        "Nailed It! 💪",
        "Up & Running! 🏃",
        "Sleep Success! ✅",
//        "Well Rested? 😊",
        "Fresh & Ready! 🌟",
        "Day Started! 🚀",
        "Alert Mode! ⚡",
        "Fully Charged! 🔋",
        "Go Time! 🎯",
    ]

    static let shouldBeSleepingGreetings = [
        "Why Up? 🤔",
        "Sleep, Please! 😴",
        "Bed Misses You 🛏️",
        "Go To Sleep! 💤",
        "Still Awake?! 👀",
        "Shhh... Sleep! 🤫",
//        "Count Sheep! 🐑",
//        "Night Rebel! 🦉",
        "Seriously, Sleep! 😤",
        "Your Bed Awaits! 🛏️",
        "Zzz NOW! 💤",
        "Close Your Eyes! 👁️",
    ]

    static let currentlySleepingGreetings = [
        "Sweet Dreams 🌙",
        "Rest Well 💤",
        "Sleep Tight 😴",
        "Dreaming... 🌌",
        "In Dreamland 💫",
        "Zzz Mode 💤",
//        "Deep Sleep 🌙",
        "Recharging... 🔋",
//        "Peaceful Sleep 🕊️",
//        "Snoozing 😴",
        "Dream Big 🌟",
        "Night Night 🌜",
        "Gn King/Queen 👑",
    ]

    // MARK: - Get Greeting

    /// Returns a time-aware greeting based on current time and user's sleep schedule
    /// - Parameters:
    ///   - currentTime: The current time (defaults to now)
    ///   - optimalSleepTime: User's target sleep time
    ///   - optimalWakeTime: User's target wake time
    ///   - isSleeping: Whether user is currently in a sleep session
    /// - Returns: A random greeting string appropriate for the time
    static func getGreeting(
        currentTime: Date = Date(),
        optimalSleepTime: Date,
        optimalWakeTime: Date,
        isSleeping: Bool
    ) -> String {
        // If actively sleeping, show sleeping messages
        if isSleeping {
            return currentlySleepingGreetings.randomElement() ?? "Sweet Dreams 🌙"
        }

        let calendar = Calendar.current
        let now = calendar.dateComponents([.hour, .minute], from: currentTime)
        let sleep = calendar.dateComponents([.hour, .minute], from: optimalSleepTime)
        let wake = calendar.dateComponents([.hour, .minute], from: optimalWakeTime)

        let currentMinutes = (now.hour ?? 0) * 60 + (now.minute ?? 0)
        let sleepMinutes = (sleep.hour ?? 22) * 60 + (sleep.minute ?? 0)
        let wakeMinutes = (wake.hour ?? 7) * 60 + (wake.minute ?? 0)

        // Check if within 1 hour BEFORE optimal sleep time
        let minutesBeforeSleep = sleepMinutes - currentMinutes
        if minutesBeforeSleep > 0 && minutesBeforeSleep <= 60 {
            return hourBeforeSleepGreetings.randomElement() ?? "Bedtime Soon! 🛏️"
        }

        // Check if within 1 hour AFTER optimal wake time
        let minutesAfterWake = currentMinutes - wakeMinutes
        if minutesAfterWake >= 0 && minutesAfterWake <= 60 {
            return hourAfterWakeGreetings.randomElement() ?? "You Made It! 🎉"
        }

        // Check if in "should be sleeping" window (between sleep time and wake time)
        if shouldBeSleepingNow(currentMinutes: currentMinutes, sleepMinutes: sleepMinutes, wakeMinutes: wakeMinutes) {
            return shouldBeSleepingGreetings.randomElement() ?? "Go To Sleep! 💤"
        }

        // Fall back to time-of-day greetings
        return getTimeOfDayGreeting(hour: now.hour ?? 12)
    }

    /// Determines if user should be sleeping based on their schedule
    private static func shouldBeSleepingNow(currentMinutes: Int, sleepMinutes: Int, wakeMinutes: Int) -> Bool {
        // Handle overnight sleep schedules (e.g., 10pm - 7am)
        if sleepMinutes > wakeMinutes {
            // Sleep time wraps past midnight
            return currentMinutes >= sleepMinutes || currentMinutes < wakeMinutes
        } else {
            // Unusual case: sleep and wake on same day
            return currentMinutes >= sleepMinutes && currentMinutes < wakeMinutes
        }
    }

    /// Returns greeting based on hour of day
    private static func getTimeOfDayGreeting(hour: Int) -> String {
        switch hour {
        case 5..<9:
            return earlyMorningGreetings.randomElement() ?? "Rise & Shine ☀️"
        case 9..<12:
            return morningGreetings.randomElement() ?? "Good Morning! ☀️"
        case 12..<17:
            return afternoonGreetings.randomElement() ?? "Good Afternoon! 🌤️"
        case 17..<20:
            return eveningGreetings.randomElement() ?? "Good Evening! 🌆"
        default:
            return nightGreetings.randomElement() ?? "Good Night 🌙"
        }
    }

    /// Get a new shuffled greeting (different from current if possible)
    static func getShuffledGreeting(
        currentGreeting: String,
        currentTime: Date = Date(),
        optimalSleepTime: Date,
        optimalWakeTime: Date,
        isSleeping: Bool
    ) -> String {
        var newGreeting: String
        var attempts = 0

        repeat {
            newGreeting = getGreeting(
                currentTime: currentTime,
                optimalSleepTime: optimalSleepTime,
                optimalWakeTime: optimalWakeTime,
                isSleeping: isSleeping
            )
            attempts += 1
        } while newGreeting == currentGreeting && attempts < 5

        return newGreeting
    }
}
