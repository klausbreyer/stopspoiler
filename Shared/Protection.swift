import Foundation
import ManagedSettings

struct ProtectionWindow: Codable, Equatable, Identifiable {
    let sportID: String
    let sportName: String
    let event: Session
    let domains: [String]
    var id: String { sportID + "/" + event.id }
}

struct ProtectionState: Codable, Equatable {
    var catalog: Catalog
    var enabledSince: [String: Date] = [:]
    var released: Set<String> = []
    var active: [ProtectionWindow] = []
    var fetchedAt: Date?
    // Optional for migration of Build 1 state. Tokens stay in the local app group.
    var selectedApps: [String: Set<ApplicationToken>]?

    var shieldedApps: Set<ApplicationToken> {
        Set(active.flatMap { selectedApps?[$0.sportID] ?? [] })
    }

    var safariDomains: Set<String> { Set(active.flatMap(\.domains)) }


    func sessions(protecting host: String) -> [ProtectionWindow] {
        active.filter { window in
            window.domains.contains { host == $0 || host.hasSuffix("." + $0) }
        }
    }

    var windows: [ProtectionWindow] {
        catalog.sports.flatMap { sport in
            sport.events.map { ProtectionWindow(sportID: sport.id, sportName: sport.name, event: $0,
                                                domains: sport.domains) }
        }.sorted { $0.event.startsAt < $1.event.startsAt }
    }

    func upcoming(at now: Date) -> [ProtectionWindow] {
        windows.filter { enabledSince[$0.sportID] != nil && $0.event.startsAt > now && !released.contains($0.id) }
    }

    mutating func replaceCatalog(with latest: Catalog) {
        catalog = latest
        active = active.map { window in
            guard let sport = latest.sports.first(where: { $0.id == window.sportID }) else { return window }
            return ProtectionWindow(sportID: sport.id, sportName: sport.name, event: window.event,
                                    domains: sport.domains)
        }
    }

    mutating func enable(_ sportID: String, at now: Date) {
        // An unwatched session from earlier today is still worth protecting.
        enabledSince[sportID] = Calendar.current.startOfDay(for: now)
    }

    mutating func disable(_ sportID: String) {
        enabledSince.removeValue(forKey: sportID)
        for window in active where window.sportID == sportID { released.insert(window.id) }
        active.removeAll { $0.sportID == sportID }
    }

    mutating func release(_ id: String) {
        released.insert(id)
        active.removeAll { $0.id == id }
    }

    mutating func advance(to now: Date) {
        // Keep a snapshot of each active lock even if contributors remove its calendar entry.
        var known = Set(active.map(\.id))
        for window in windows {
            guard let since = enabledSince[window.sportID], window.event.startsAt >= since,
                  window.event.startsAt <= now, !released.contains(window.id),
                  known.insert(window.id).inserted else { continue }
            active.append(window)
        }
    }
}
