import ActivityKit
import Foundation

/// Shared between the Runner app and the widget extension. Contains no
/// passenger identity, no PIN and no precise location: only display text and
/// progress for the active sandbox trip.
struct TripActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var status: String
    var instruction: String
    var remainingKilometers: Double
    var remainingMinutes: Int
    var driverName: String
  }

  var tripID: String
  var origin: String
  var destination: String
}
