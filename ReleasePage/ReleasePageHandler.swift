import SafariServices

final class ReleasePageHandler: NSObject, NSExtensionRequestHandling {
    // Only the active domain list leaves the app group. Safari never sends us a visited URL.
    private struct Snapshot: Decodable {
        struct Window: Decodable { let domains: [String] }
        let active: [Window]
    }

    func beginRequest(with context: NSExtensionContext) {
        do {
            let file = try SafariRules.file("protection.json")
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: file))
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: Array(Set(snapshot.active.flatMap(\.domains)))]
            context.completeRequest(returningItems: [response])
        } catch {
            context.cancelRequest(withError: error)
        }
    }
}
