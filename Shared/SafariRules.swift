import Foundation

enum SafariRules {
    static let group = "group.de.klausbreyer.stopspoiler"
    static let identifier = "de.klausbreyer.stopspoiler.safari"

    static let releasePageIdentifier = "de.klausbreyer.stopspoiler.releasepage"

    static func releaseDomain(from url: URL) -> String? {
        guard url.scheme == "stopspoiler", url.host == "release", url.path.isEmpty,
              url.user == nil, url.password == nil, url.port == nil,
              let domain = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "domain" })?.value?.lowercased(),
              domain.range(of: #"^(?:[a-z0-9-]+\.)+[a-z]{2,63}$"#, options: .regularExpression) != nil
        else { return nil }
        return domain
    }

    static func file(_ name: String) throws -> URL {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return root.appendingPathComponent(name)
    }

    static func data(for domains: Set<String>) throws -> Data {
        // Match the host and its subdomains, including URLs with ports. Never match a
        // domain appearing only in another site's path or as a prefix of its hostname.
        let patterns = domains.sorted().map {
            "^https?://([^/@]+@)?([a-z0-9-]+\\.)*" + NSRegularExpression.escapedPattern(for: $0) + "(:[0-9]+)?/"
        }
        // WebKit requires a nonempty rule list. The fallback cannot match an HTTP URL.
        let rules = (patterns.isEmpty ? ["^https?:///$"] : patterns).map {
            ["trigger": ["url-filter": $0, "resource-type": ["document"], "load-context": ["top-frame"]], "action": ["type": "block"]]
        }
        return try JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys])
    }

    static func current() throws -> Data {
        let url = try file("safari-rules.json")
        return FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : try data(for: [])
    }
}
