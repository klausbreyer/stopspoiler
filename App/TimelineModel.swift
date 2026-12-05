import FamilyControls
import Foundation
import SwiftUI
import ManagedSettings
import SafariServices

@MainActor
final class TimelineModel: ObservableObject {
    @Published var state: ProtectionState?
    private(set) var evaluatedAt = Date()
    @Published var issue: String?
    @Published var downloadIssue: String?
    @Published var busy = false
    @Published var authorized = false
    @Published var safariEnabled = false
    @Published var safariApplied = false
    @Published var safariFailed = false
    private var safariRevision = 0
    let usesFixture: Bool
    private let clockOffset: TimeInterval
    private var lastAttempt: Date?
    private var refreshing = false
    private var restoredAuthorization = false
    var now: Date { Date().addingTimeInterval(clockOffset) }

    init() {
        #if DEBUG && targetEnvironment(simulator)
        let env = ProcessInfo.processInfo.environment
        usesFixture = env["STOPSPOILER_TEST_CATALOG"] != nil
        clockOffset = usesFixture ? (env["STOPSPOILER_TEST_NOW"].flatMap(ISO8601DateFormatter().date(from:))?.timeIntervalSinceNow ?? 0) : 0
        if let encoded = env["STOPSPOILER_TEST_CATALOG"], let data = Data(base64Encoded: encoded) {
            do {
                let fixture = try Catalog.read(data)
                state = try Runtime.update(at: now, fixture: true) { s in
                    if env["STOPSPOILER_TEST_RESET"] == "1" { s = ProtectionState(catalog: fixture) }
                    s.catalog = fixture
                }
            } catch { issue = error.localizedDescription }
        }
        #else
        usesFixture = false
        clockOffset = 0
        #endif
    }

    @discardableResult
    func reconcile(_ change: (inout ProtectionState) throws -> Void = { _ in }) -> Bool {
        authorized = usesFixture || AuthorizationCenter.shared.authorizationStatus == .approved
        do {
            let instant = now
            let snapshot = try Runtime.update(at: instant, fixture: usesFixture, mutate: change)
            evaluatedAt = instant
            state = snapshot
            refreshSafari()
            do {
                if authorized && !usesFixture { try Runtime.schedule(snapshot, at: instant) }
                issue = nil
            } catch { issue = "Startplanung fehlgeschlagen. Ziehe zum erneuten Planen die Zeitleiste nach unten. " + error.localizedDescription }
            return true
        } catch { issue = error.localizedDescription; return false }
    }

    func refresh(force: Bool = false) async {
        reconcile()
        // Family Controls starts at notDetermined each launch, including for an approved app.
        if !usesFixture, !restoredAuthorization, let state,
           !state.enabledSince.isEmpty || state.selectedApps != nil,
           AuthorizationCenter.shared.authorizationStatus == .notDetermined {
            restoredAuthorization = true
            await authorize()
        }
        guard !usesFixture, !refreshing,
              force || lastAttempt.map({ Date().timeIntervalSince($0) > 300 }) != false else { return }
        refreshing = true
        defer { refreshing = false }
        lastAttempt = Date()
        do {
            let update = try await Catalog.fetch(cached: state?.catalog)
            reconcile {
                $0.replaceCatalog(with: update.catalog)
                $0.fetchedAt = Date()
            }
            downloadIssue = update.missing.isEmpty ? nil : "Liste nicht aktualisiert: " + update.missing.joined(separator: ", ")
        } catch { downloadIssue = "Gespeicherter Kalender in Verwendung. Zum Aktualisieren nach unten ziehen." }
    }

    private func refreshSafari() {
        if usesFixture { safariEnabled = true; safariApplied = true; return }
        safariRevision += 1
        let revision = safariRevision
        let desired = try? SafariRules.current()
        let applied = try? Data(contentsOf: SafariRules.file("safari-applied.json"))
        safariApplied = safariEnabled && desired != nil && desired == applied
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: SafariRules.identifier) { result, _ in
            let enabled = result?.isEnabled == true
            Task { @MainActor in
                guard self.safariRevision == revision else { return }
                self.safariEnabled = enabled
                guard enabled else { self.safariApplied = false; self.safariFailed = false; return }
                Runtime.reloadSafari { applied in
                    Task { @MainActor in
                        if self.safariRevision == revision {
                            self.safariApplied = applied
                            self.safariFailed = !applied
                        }
                    }
                }
            }
        }
    }

    func authorize() async {
        busy = true
        defer { busy = false }
        do {
            if !usesFixture { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) }
            reconcile()
        } catch { issue = "Bildschirmzeit-Zugriff fehlt. Erlaube den Zugriff in den Einstellungen." }
    }

    func apps(for id: String) -> Set<ApplicationToken> {
        state?.selectedApps?[id] ?? []
    }

    func save(_ apps: Set<ApplicationToken>, for sport: Sport, enable: Bool) -> Bool {
        var all = state?.selectedApps ?? [:]
        all[sport.id] = apps
        guard Set(all.values.flatMap { $0 }).count <= 50 else {
            issue = "Wähle insgesamt höchstens 50 verschiedene Apps."
            return false
        }
        return reconcile { state in
            state.selectedApps = all
            if enable && state.enabledSince[sport.id] == nil { state.enable(sport.id, at: now) }
        }
    }

    func waitForNextStart(_ date: Date?) async {
        guard let date else { return }
        do {
            try await Task.sleep(for: .seconds(max(0, date.timeIntervalSince(now))))
            reconcile()
        } catch { /* The visible schedule changed while waiting. */ }
    }
}
