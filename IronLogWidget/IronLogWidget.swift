import ActivityKit
import WidgetKit
import SwiftUI

@main
struct IronLogWidgets: WidgetBundle {
    var body: some Widget { RestWidget() }
}

struct RestWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestAttributes.self) { context in
            HStack {
                Image(systemName: "dumbbell.fill")
                VStack(alignment: .leading) {
                    Text(context.attributes.title).font(.headline)
                    Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                        .monospacedDigit()
                }
            }.padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "dumbbell.fill") }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.start...context.state.end, countsDown: true).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) { Text(context.attributes.title) }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
            } compactTrailing: {
                Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                    .monospacedDigit().frame(width: 48)
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }
}
