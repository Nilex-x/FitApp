import ActivityKit
import FitCore

/// Données de la Live Activity, communes à l'app et à l'extension.
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var timer: RestTimer
        var exerciseName: String
    }
}
