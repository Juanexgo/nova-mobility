import ActivityKit
import SwiftUI
import WidgetKit

@main
struct NOVAProgressBundle: WidgetBundle {
  var body: some Widget {
    NOVAProgressLiveActivity()
  }
}

struct NOVAProgressLiveActivity: Widget {
  private let obsidian = Color(red: 0.035, green: 0.035, blue: 0.043)
  private let electricBlue = Color(red: 0.145, green: 0.388, blue: 0.921)

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TripActivityAttributes.self) { context in
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("NOVA").font(.headline).bold()
          Spacer()
          Text(context.state.status).font(.caption).foregroundStyle(.secondary)
        }
        Text(context.state.instruction).font(.title3).bold().lineLimit(2)
        HStack(spacing: 16) {
          Label(
            String(format: "%.1f km", context.state.remainingKilometers),
            systemImage: "road.lanes")
          Label("\(context.state.remainingMinutes) min", systemImage: "clock")
          Spacer()
          Text(context.state.driverName).font(.caption2)
        }
        HStack(spacing: 6) {
          Text(context.attributes.origin).lineLimit(1)
          Image(systemName: "arrow.right")
          Text(context.attributes.destination).lineLimit(1)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
      }
      .padding()
      .foregroundStyle(.white)
      .activityBackgroundTint(obsidian)
      .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Text("NOVA").font(.caption).bold()
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text("\(context.state.remainingMinutes) min").font(.caption).bold()
        }
        DynamicIslandExpandedRegion(.center) {
          Text(context.state.instruction).font(.headline).lineLimit(2)
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack(spacing: 8) {
            Text(context.attributes.origin).lineLimit(1)
            Image(systemName: "arrow.right")
            Text(context.attributes.destination).lineLimit(1)
            Spacer()
            Text(String(format: "%.1f km", context.state.remainingKilometers)).bold()
          }
          .font(.caption2)
        }
      } compactLeading: {
        Image(systemName: "location.north.fill").foregroundStyle(electricBlue)
      } compactTrailing: {
        Text("\(context.state.remainingMinutes)m").font(.caption2)
      } minimal: {
        Image(systemName: "location.north.fill").foregroundStyle(electricBlue)
      }
      .keylineTint(electricBlue)
    }
  }
}
