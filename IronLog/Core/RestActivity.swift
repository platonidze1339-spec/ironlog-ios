import ActivityKit
import Foundation

@MainActor
final class RestActivity {
    static let shared = RestActivity()
    private var activity: Activity<RestAttributes>?

    func start(until end: Date) async throws {
        await stop()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RestAttributes.ContentState(start: Date(), end: end)
        activity = try Activity.request(
            attributes: RestAttributes(title: "Отдых между подходами"),
            content: ActivityContent(state: state, staleDate: end), pushType: nil
        )
    }
    func stop() async {
        for activity in Activity<RestAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
    }
}
