import SwiftUI
import FamilyControls

@main
struct StopSpoilerApp: App {
    @StateObject private var model = TimelineModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            TimelineView(model: model)
                .onReceive(AuthorizationCenter.shared.$authorizationStatus) { status in
                    if !model.usesFixture && model.authorized != (status == .approved) {
                        Task { @MainActor in model.reconcile() }
                    }
                }
                .task(id: phase) {
                    if phase == .active { await model.refresh() }
                }
        }
    }
}
