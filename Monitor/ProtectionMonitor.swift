import DeviceActivity
import Foundation
import OSLog

final class ProtectionMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reconcile()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        reconcile()
    }

    private func reconcile() {
        do {
            try Runtime.update(at: Date())
        } catch {
            Logger(subsystem: "de.klausbreyer.stopspoiler", category: "monitor")
                .error("Could not reconcile protection: \(error.localizedDescription, privacy: .public)")
        }
    }
}
