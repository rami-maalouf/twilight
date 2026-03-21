import TelemetryDeck

/// Centralized analytics tracking helper for TelemetryDeck
struct Analytics {
    /// Track an event with optional parameters
    static func track(_ event: String, with parameters: [String: String] = [:]) {
        #if !DEBUG
        TelemetryDeck.signal(event, parameters: parameters)
        #endif
    }

    static func boolString(_ value: Bool) -> String {
        value ? "true" : "false"
    }
}
