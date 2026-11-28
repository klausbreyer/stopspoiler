import Darwin
import DeviceActivity
import Foundation
import ManagedSettings
import SafariServices

enum Runtime {
    static let group = SafariRules.group
    static let heartbeat = DeviceActivityName("daily")

    // The app and monitor can wake together. Persist and apply the same locked snapshot.
    @discardableResult
    static func update(at now: Date, simulated: Bool = false, fixture: Bool = false,
                       mutate: (inout ProtectionState) throws -> Void = { _ in }) throws -> ProtectionState {
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw ProtectionError.storage
        }
        let basename = fixture ? "simulated" : "protection"
        let fd = open(directory.appendingPathComponent(basename + ".lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw ProtectionError.storage }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw ProtectionError.storage }
        defer { flock(fd, LOCK_UN) }
        let file = directory.appendingPathComponent(basename + ".json")
        var state: ProtectionState
        if FileManager.default.fileExists(atPath: file.path) {
            state = try JSONDecoder().decode(ProtectionState.self, from: Data(contentsOf: file))
        } else {
            guard let directory = Bundle.main.resourceURL else { throw ProtectionError.catalog }
            let bundled = try Catalog.load(from: directory) { try Data(contentsOf: $0) }
            state = ProtectionState(catalog: bundled)
            state.splitCatalog = true
        }
        let previous = state
        if !fixture && state.splitCatalog != true {
            guard let directory = Bundle.main.resourceURL else { throw ProtectionError.catalog }
            state.advance(to: now)
            state.replaceCatalog(with: try Catalog.load(from: directory) { try Data(contentsOf: $0) })
            state.splitCatalog = true
            state.fetchedAt = nil
        }
        state.advance(to: now)
        try mutate(&state)
        state.advance(to: now)
        if previous != state || !FileManager.default.fileExists(atPath: file.path) {
            try JSONEncoder().encode(state).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        if !simulated {
            let store = ManagedSettingsStore(named: .init("stopspoiler"))
            // Remove the previous version's system web filter and bundle-ID restrictions.
            store.webContent.blockedByFilter = nil
            store.application.blockedApplications = nil
            store.shield.applications = state.shieldedApps.isEmpty ? nil : state.shieldedApps
        }
        if !fixture {
            let rules = try SafariRules.data(for: state.safariDomains)
            let url = try SafariRules.file("safari-rules.json")
            if (try? Data(contentsOf: url)) != rules {
                let receipt = try SafariRules.file("safari-applied.json")
                if FileManager.default.fileExists(atPath: receipt.path) { try FileManager.default.removeItem(at: receipt) }
                try rules.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
        return state
    }

    // The provider reads the latest atomically published rules. Only acknowledge a
    // completed reload, and retry when another process changed the rules mid-flight.
    static func reloadSafari(completion: @escaping (Bool) -> Void) {
        do {
            let requested = try SafariRules.current()
            let receipt = try SafariRules.file("safari-applied.json")
            if (try? Data(contentsOf: receipt)) == requested { completion(true); return }
            SFContentBlockerManager.reloadContentBlocker(withIdentifier: SafariRules.identifier) { error in
                guard error == nil else { completion(false); return }
                do {
                    try requested.write(to: receipt, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    if try SafariRules.current() != requested { reloadSafari(completion: completion) }
                    else { completion(true) }
                } catch { completion(false) }
            }
        } catch { completion(false) }
    }

    // All sessions of a sport share its list. Once locked, only an action in the app can
    // unlock it. Re-arm the next start when that happens. A daily wake catches missed starts.
    static func plannedSchedules(_ state: ProtectionState, at now: Date) -> [DeviceActivityName: DeviceActivitySchedule] {
        var seenSports = Set<String>()
        let nextPerSport = state.upcoming(at: now).filter { seenSports.insert($0.sportID).inserted }
        let starts = Set(nextPerSport.map { $0.event.startsAt })
        let calendar = Calendar(identifier: .gregorian)
        var desired: [DeviceActivityName: DeviceActivitySchedule] = [:]
        for start in starts {
            let name = DeviceActivityName("start-\(Int(start.timeIntervalSince1970))")
            func parts(_ date: Date) -> DateComponents {
                var utc = calendar
                utc.timeZone = TimeZone(secondsFromGMT: 0)!
                return utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: date)
            }
            desired[name] = DeviceActivitySchedule(intervalStart: parts(start),
                intervalEnd: parts(start.addingTimeInterval(86400)), repeats: false)
        }
        if !state.enabledSince.isEmpty {
            desired[heartbeat] = DeviceActivitySchedule(intervalStart: .init(hour: 0, minute: 0),
                                                       intervalEnd: .init(hour: 23, minute: 59), repeats: true)
        }
        return desired
    }

    static func schedule(_ state: ProtectionState, at now: Date) throws {
        let desired = plannedSchedules(state, at: now)
        let center = DeviceActivityCenter()
        let existing = Set(center.activities)
        let obsolete = existing.subtracting(desired.keys)
        if !obsolete.isEmpty { center.stopMonitoring(Array(obsolete)) }
        for (name, schedule) in desired where !existing.contains(name) {
            try center.startMonitoring(name, during: schedule)
        }
    }
}
