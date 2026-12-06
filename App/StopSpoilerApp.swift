import SwiftUI
import FamilyControls

@main
struct StopSpoilerApp: App {
    @StateObject private var model = TimelineModel()
    @Environment(\.scenePhase) private var phase
    @State private var releaseDomain: String?

    var body: some Scene {
        WindowGroup {
            Group {
                if let releaseDomain {
                    DomainReleaseView(domain: releaseDomain, model: model) { self.releaseDomain = nil }
                } else {
                    TimelineView(model: model)
                }
            }
                .onOpenURL { url in
                    guard let domain = SafariRules.releaseDomain(from: url) else { return }
                    model.reconcile()
                    releaseDomain = domain
                }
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

private struct DomainReleaseView: View {
    let domain: String
    @ObservedObject var model: TimelineModel
    let close: () -> Void

    private var sessions: [ProtectionWindow] {
        model.state?.sessions(protecting: domain) ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                if let issue = model.issue { Text(issue) }
                if sessions.isEmpty {
                    Text("Für diese Website ist keine Session mehr gesperrt.")
                    Button("Zur Zeitleiste", action: close)
                } else {
                    Section {
                        ForEach(sessions) { window in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(window.event.title).font(.headline)
                                Text("\(window.sportName) · \(window.event.meeting)")
                                Button("Jetzt freigeben") {
                                    if model.reconcile({ $0.release(window.id) }), sessions.isEmpty { close() }
                                }
                            }.padding(.vertical, 4)
                        }
                    } header: { Text(domain) }
                    footer: {
                        if sessions.count > 1 {
                            Text("Diese Website bleibt bis zur letzten Freigabe gesperrt.")
                        }
                    }
                }
            }
            .navigationTitle("Session freigeben")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", action: close) } }
        }
    }
}
