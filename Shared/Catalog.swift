import Foundation

struct Session: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let meeting: String
    var startsAt: Date
    var endsAt: Date
    let source: URL
}

struct ListedApp: Codable, Equatable, Identifiable {
    let id: String // Bundle identifier published by the app developer.
    let name: String
}

struct Sport: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let domains: [String]
    let apps: [ListedApp]
    var events: [Session]
}

struct Catalog: Codable, Equatable {
    let version: Int
    var sports: [Sport]

    static let remote = URL(string: "https://raw.githubusercontent.com/klausbreyer/stopspoiler/main/Catalog/catalog.json")!

    static func read(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let catalog = try decoder.decode(Self.self, from: data)
        let sports = catalog.sports
        func validID(_ id: String) -> Bool {
            id.range(of: #"^[a-zA-Z0-9_-]+$"#, options: .regularExpression) != nil
        }
        guard catalog.version == 1, !sports.isEmpty,
              Set(sports.map(\.id)).count == sports.count,
              Set(sports.flatMap(\.domains)).count <= 50,
              Set(sports.flatMap(\.apps).map(\.id)).count <= 50 else { throw ProtectionError.catalog }
        for sport in sports {
            guard validID(sport.id), !sport.name.isEmpty,
                  !sport.domains.isEmpty || !sport.apps.isEmpty,
                  sport.domains.allSatisfy({ $0.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$"#, options: .regularExpression) != nil }),
                  Set(sport.apps.map(\.id)).count == sport.apps.count,
                  sport.apps.allSatisfy({ !$0.name.isEmpty && $0.id.range(of: #"^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil }),
                  Set(sport.events.map(\.id)).count == sport.events.count,
                  sport.events.allSatisfy({ validID($0.id) && !$0.title.isEmpty && !$0.meeting.isEmpty && $0.startsAt < $0.endsAt && $0.source.scheme == "https" && $0.source.host != nil })
            else { throw ProtectionError.catalog }
        }
        return catalog
    }
}

enum ProtectionError: LocalizedError {
    case catalog, storage, download
    var errorDescription: String? {
        switch self {
        case .catalog: "Der Kalender enthält ungültige Einträge."
        case .storage: "Der gemeinsame Speicher ist nicht verfügbar."
        case .download: "GitHub konnte den Kalender nicht liefern."
        }
    }
}
