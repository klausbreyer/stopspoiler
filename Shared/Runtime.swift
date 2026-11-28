import Darwin
import DeviceActivity
import Foundation
import ManagedSettings

enum Runtime {
    static let group = "group.de.klausbreyer.stopspoiler"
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
            guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json") else {
                throw ProtectionError.catalog
            }
            state = try ProtectionState(catalog: Catalog.read(Data(contentsOf: url)))
        }
        let previous = state
        state.advance(to: now)
        try mutate(&state)
        state.advance(to: now)
        if previous != state || !FileManager.default.fileExists(atPath: file.path) {
            try JSONEncoder().encode(state).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        if !simulated {
            let store = ManagedSettingsStore(named: .init("stopspoiler"))
            let domains = Set(state.active.flatMap(\.domains).map(WebDomain.init(domain:)))
            let apps = Set(state.active.flatMap(\.apps).map { Application(bundleIdentifier: $0.id) })
            store.webContent.blockedByFilter = domains.isEmpty ? nil : .specific(domains)
            store.application.blockedApplications = apps.isEmpty ? nil : apps
        }
        return state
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
