import Foundation

struct Session: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let meeting: String
    var startsAt: Date
    var endsAt: Date?
    let source: URL
}

struct Sport: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let domains: [String]
    var events: [Session]
}

struct Catalog: Codable, Equatable {
    let version: Int
    var sports: [Sport]

    static let directory = URL(string: "https://raw.githubusercontent.com/klausbreyer/stopspoiler/main/Catalog/")!
    static func source(_ id: String) -> URL {
        directory.appendingPathComponent("sports").appendingPathComponent(id + ".json")
    }

    private struct Index: Decodable {
        let version: Int
        let sports: [String]
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func load(from directory: URL, readFile: (URL) throws -> Data) throws -> Self {
        let index = try readIndex(readFile(directory.appendingPathComponent("index.json")))
        let sports = try index.sports.map { id in
            try readSport(readFile(directory.appendingPathComponent("sports/\(id).json")), id: id)
        }
        return try validate(Self(version: index.version, sports: sports))
    }

    static func fetch(cached: Catalog?, readFile: (URL) async throws -> Data = download)
        async throws -> (catalog: Self, missing: [String]) {
        let index = try readIndex(await readFile(directory.appendingPathComponent("index.json")))
        var sports: [Sport] = []
        var missing: [String] = []
        for id in index.sports {
            do {
                sports.append(try readSport(await readFile(source(id)), id: id))
            } catch {
                try Task.checkCancellation()
                let saved = cached?.sports.first { $0.id == id }
                if let saved { sports.append(saved) }
                missing.append(saved?.name ?? id)
            }
        }
        return (try validate(Self(version: index.version, sports: sports)), missing)
    }

    static func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData)
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ProtectionError.download }
        return data
    }

    private static func readIndex(_ data: Data) throws -> Index {
        let index = try decoder.decode(Index.self, from: data)
        guard index.version == 1, !index.sports.isEmpty, Set(index.sports).count == index.sports.count,
              index.sports.allSatisfy(validID) else { throw ProtectionError.catalog }
        return index
    }

    private static func readSport(_ data: Data, id: String) throws -> Sport {
        let sport = try decoder.decode(Sport.self, from: data)
        guard sport.id == id else { throw ProtectionError.catalog }
        try validate(sport)
        return sport
    }

    static func read(_ data: Data) throws -> Self {
        try validate(decoder.decode(Self.self, from: data))
    }

    private static func validID(_ id: String) -> Bool {
        id.range(of: #"^[a-zA-Z0-9_-]+$"#, options: .regularExpression) != nil
    }

    private static func validate(_ catalog: Self) throws -> Self {
        let sports = catalog.sports
        guard catalog.version == 1, !sports.isEmpty,
              Set(sports.map(\.id)).count == sports.count else { throw ProtectionError.catalog }
        try sports.forEach(validate)
        return catalog
    }

    private static func validate(_ sport: Sport) throws {
        let domainPattern = #"^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,63}$"#
        guard validID(sport.id), !sport.name.isEmpty,
              sport.domains.allSatisfy({ $0.range(of: domainPattern, options: .regularExpression) != nil }),
              Set(sport.events.map(\.id)).count == sport.events.count else { throw ProtectionError.catalog }
        for event in sport.events {
            guard validID(event.id), !event.title.isEmpty, !event.meeting.isEmpty,
                  event.endsAt.map({ event.startsAt < $0 }) ?? true,
                  event.source.scheme == "https", event.source.host != nil else { throw ProtectionError.catalog }
        }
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
