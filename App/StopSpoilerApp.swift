import SwiftUI

@main
struct StopSpoilerApp: App {
    @StateObject private var model = TimelineModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            TimelineView(model: model)
                .task(id: phase) {
                    if phase == .active { await model.refresh() }
                }
        }
    }
}
