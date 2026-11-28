import FamilyControls
import Foundation
import SwiftUI

@MainActor
final class TimelineModel: ObservableObject {
    @Published var state: ProtectionState?
    private(set) var evaluatedAt = Date()
    @Published var issue: String?
    @Published var downloadIssue: String?
    @Published var busy = false
    @Published var authorized = false
    let simulated: Bool
    let usesFixture: Bool
    private let clockOffset: TimeInterval
    private var lastAttempt: Date?
    private var refreshing = false
    var now: Date { Date().addingTimeInterval(clockOffset) }

    init() {
        #if DEBUG && targetEnvironment(simulator)
        let env = ProcessInfo.processInfo.environment
        simulated = true
        usesFixture = env["STOPSPOILER_TEST_CATALOG"] != nil
        clockOffset = env["STOPSPOILER_TEST_NOW"].flatMap(ISO8601DateFormatter().date(from:))?.timeIntervalSinceNow ?? 0
        if let encoded = env["STOPSPOILER_TEST_CATALOG"], let data = Data(base64Encoded: encoded) {
            do {
                let fixture = try Catalog.read(data)
                state = try Runtime.update(at: now, simulated: true, fixture: true) { s in
                    if env["STOPSPOILER_TEST_RESET"] == "1" { s = ProtectionState(catalog: fixture) }
                    s.catalog = fixture
                }
            } catch { issue = error.localizedDescription }
        }
        #else
        simulated = false
        usesFixture = false
        clockOffset = 0
        #endif
    }

    func reconcile(_ change: (inout ProtectionState) throws -> Void = { _ in }) {
        authorized = simulated || AuthorizationCenter.shared.authorizationStatus == .approved
        do {
            let instant = now
            let snapshot = try Runtime.update(at: instant, simulated: simulated, fixture: usesFixture, mutate: change)
            evaluatedAt = instant
            state = snapshot
            if authorized && !simulated { try Runtime.schedule(snapshot, at: instant) }
            issue = nil
        } catch { issue = error.localizedDescription }
    }

    func refresh(force: Bool = false) async {
        reconcile()
        guard !usesFixture, !refreshing,
              force || lastAttempt.map({ Date().timeIntervalSince($0) > 300 }) != false else { return }
        refreshing = true
        defer { refreshing = false }
        lastAttempt = Date()
        do {
            var request = URLRequest(url: Catalog.remote, cachePolicy: .reloadRevalidatingCacheData)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw ProtectionError.download }
            let catalog = try Catalog.read(data)
            reconcile {
                $0.replaceCatalog(with: catalog)
                $0.fetchedAt = Date()
            }
            downloadIssue = nil
        } catch { downloadIssue = "Gespeicherter Kalender in Verwendung. Zum Aktualisieren nach unten ziehen." }
    }

    func enable(_ id: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if !simulated { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) }
            reconcile { $0.enable(id, at: now) }
        } catch { issue = "Bildschirmzeit konnte den Zugriff nicht erlauben. Prüfe die Berechtigung in den Einstellungen und versuche es erneut." }
    }

    func waitForNextStart(_ date: Date?) async {
        guard let date else { return }
        do {
            try await Task.sleep(for: .seconds(max(0, date.timeIntervalSince(now))))
            reconcile()
        } catch { /* The visible schedule changed while waiting. */ }
    }
}
