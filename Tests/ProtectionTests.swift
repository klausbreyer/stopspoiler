import XCTest
import WebKit
import ManagedSettings
@testable import StopSpoiler

final class ProtectionTests: XCTestCase {
    func fixture() throws -> Catalog {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "test", withExtension: "json"))
        return try Catalog.read(Data(contentsOf: url))
    }

    func testLocksOutliveEventAndCatalogAndReleaseIndependently() throws {
        var state = ProtectionState(catalog: try fixture())
        let sport = state.catalog.sports[0]
        let quali = sport.events[0], race = sport.events[1]
        state.enable(sport.id, at: quali.startsAt.addingTimeInterval(-1))
        state.advance(to: quali.startsAt.addingTimeInterval(-1))
        XCTAssertTrue(state.active.isEmpty)
        state.advance(to: quali.startsAt)
        XCTAssertEqual(state.active.map(\.event.id), [quali.id])
        state.advance(to: race.endsAt!.addingTimeInterval(86400))
        XCTAssertEqual(state.active.count, 2)
        state.catalog.sports.removeAll()
        state = try JSONDecoder().decode(ProtectionState.self, from: JSONEncoder().encode(state))
        state.release("test/" + quali.id)
        XCTAssertEqual(state.active.map(\.domains), [["example.org"]])
        state.catalog = try fixture()
        state.advance(to: race.endsAt!)
        XCTAssertEqual(state.active.map(\.event.id), [race.id])
        state.disable("test")
        XCTAssertTrue(state.active.isEmpty)
        XCTAssertTrue(state.enabledSince.isEmpty)
    }

    func testReleaseBeforeRaceRearmsAtRaceStart() throws {
        var state = ProtectionState(catalog: try fixture())
        let events = state.catalog.sports[0].events
        state.enable("test", at: events[0].startsAt)
        state.advance(to: events[0].endsAt!)
        state.release("test/test-quali")
        state.advance(to: events[1].startsAt.addingTimeInterval(-1))
        XCTAssertTrue(state.active.isEmpty)
        state.advance(to: events[1].startsAt)
        XCTAssertEqual(state.active.map(\.event.id), ["test-race"])
    }

    func testMonitorMovesFromQualifyingToRaceAndStopsWhenDisabled() throws {
        var state = ProtectionState(catalog: try fixture())
        let events = state.catalog.sports[0].events
        let before = events[0].startsAt.addingTimeInterval(-60)
        XCTAssertTrue(Runtime.plannedSchedules(state, at: before).isEmpty)
        state.enable("test", at: before)
        func plannedStart(at instant: Date) throws -> Date {
            let schedules = Runtime.plannedSchedules(state, at: instant)
            XCTAssertEqual(schedules.count, 2)
            XCTAssertTrue(try XCTUnwrap(schedules[Runtime.heartbeat]).repeats)
            let start = try XCTUnwrap(schedules.first(where: { $0.key != Runtime.heartbeat })?.value)
            XCTAssertFalse(start.repeats)
            return try XCTUnwrap(Calendar(identifier: .gregorian).date(from: start.intervalStart))
        }
        XCTAssertEqual(try plannedStart(at: before), events[0].startsAt)
        state.advance(to: events[0].endsAt!)
        state.release("test/test-quali")
        XCTAssertEqual(try plannedStart(at: events[0].endsAt!), events[1].startsAt)
        state.disable("test")
        XCTAssertTrue(Runtime.plannedSchedules(state, at: events[0].endsAt!).isEmpty)
    }

    func testRefreshUpdatesActiveListWithoutDroppingRemovedSession() throws {
        var state = ProtectionState(catalog: try fixture())
        let start = state.catalog.sports[0].events[0].startsAt
        state.enable("test", at: start)
        state.advance(to: start)
        let sport = Sport(id: "test", name: "Test", domains: ["example.net"], events: [])
        state.replaceCatalog(with: Catalog(version: 1, sports: [sport]))
        XCTAssertEqual(state.active.map(\.domains), [["example.net"]])
        XCTAssertEqual(state.active.map(\.event.id), ["test-quali"])
    }

    func testIndependentListsAndOverlappingSafariRules() throws {
        let event = try fixture().sports[0].events[0]
        let sports = [
            Sport(id: "first", name: "Erste", domains: ["shared.example", "first.example"], events: [event]),
            Sport(id: "second", name: "Zweite", domains: ["shared.example", "second.example"], events: [event])
        ]
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let catalog = try Catalog.load(from: URL(fileURLWithPath: "/fixture")) { url in
            if url.lastPathComponent == "index.json" { return Data(#"{"version":1,"sports":["first","second"]}"#.utf8) }
            let id = url.deletingPathExtension().lastPathComponent
            return try encoder.encode(XCTUnwrap(sports.first { $0.id == id }))
        }
        var state = ProtectionState(catalog: catalog)
        for sport in sports { state.enable(sport.id, at: event.startsAt) }
        state.advance(to: event.startsAt)
        XCTAssertEqual(state.safariDomains, ["shared.example", "first.example", "second.example"])
        state.disable("first")
        XCTAssertEqual(state.safariDomains, ["shared.example", "second.example"])
        XCTAssertTrue(state.shieldedApps.isEmpty)
    }

    func testBrokenSportKeepsItsOwnCacheWhileAnotherUpdates() async throws {
        let original = try fixture()
        let fresh = """
        {"id":"fresh","name":"Neu","domains":["example.net"],"events":[]}
        """
        let update = try await Catalog.fetch(cached: original) { url in
            switch url.lastPathComponent {
            case "index.json": Data(#"{"version":1,"sports":["fresh","test"]}"#.utf8)
            case "fresh.json": Data(fresh.utf8)
            default: Data(#"{"id":"test","name":"Test","domains":["broken domain"],"events":[]}"#.utf8)
            }
        }
        XCTAssertEqual(update.catalog.sports.map(\.id), ["fresh", "test"])
        XCTAssertEqual(update.catalog.sports.last, original.sports.first)
        XCTAssertEqual(update.missing, ["Test"])
    }

    func testOnlyLocallyChosenAppsOfActiveSportsAreShielded() throws {
        // Opaque fixture values exercise set membership only. iOS issues real tokens in its picker.
        func token(_ value: UInt8) throws -> ApplicationToken {
            let json = try JSONEncoder().encode(["data": Data([value])])
            return try JSONDecoder().decode(ApplicationToken.self, from: json)
        }
        let first = try token(1), shared = try token(2)
        var state = ProtectionState(catalog: try fixture())
        let event = state.catalog.sports[0].events[0]
        state.catalog.sports.append(Sport(id: "other", name: "Zweiter Test", domains: [], events: [event]))
        state.selectedApps = ["test": [first, shared], "other": [shared]]
        state.enable("test", at: event.startsAt)
        state.enable("other", at: event.startsAt)
        state.advance(to: event.startsAt)
        XCTAssertEqual(state.shieldedApps, [first, shared])
        state.release("test/" + event.id)
        XCTAssertEqual(state.shieldedApps, [shared])
        state.disable("other")
        XCTAssertTrue(state.shieldedApps.isEmpty)
        XCTAssertEqual(state.selectedApps?["test"], [first, shared])
    }

    func testReleaseLinkFindsOnlySessionsProtectingTheRequestedHost() throws {
        let catalog = try fixture()
        let sport = try XCTUnwrap(catalog.sports.first)
        let event = try XCTUnwrap(sport.events.first)
        var state = ProtectionState(catalog: catalog)
        state.active = ["sky.de", "sport.sky.de", "kicker.de"].map {
            ProtectionWindow(sportID: $0, sportName: $0, event: event, domains: [$0])
        }
        let url = try XCTUnwrap(URL(string: "stopspoiler://release?domain=Sport.Sky.de"))
        let host = try XCTUnwrap(SafariRules.releaseDomain(from: url))
        let matches = state.sessions(protecting: host)
        XCTAssertEqual(matches.map(\.sportID), ["sky.de", "sport.sky.de"])
        state.release(matches[0].id)
        XCTAssertEqual(state.sessions(protecting: host).map(\.sportID), ["sport.sky.de"])
        XCTAssertTrue(state.sessions(protecting: "notsky.de").isEmpty)
        XCTAssertTrue(state.sessions(protecting: "sky.de.example.org").isEmpty)
        for invalid in ["https://release?domain=sky.de", "stopspoiler://release", "stopspoiler://release?domain=sky.de/path"] {
            XCTAssertNil(SafariRules.releaseDomain(from: try XCTUnwrap(URL(string: invalid))))
        }
    }

    @MainActor
    func testWebKitLoadsTheEmbeddedReleasePageExtension() async throws {
        guard #available(iOS 18.4, *) else { throw XCTSkip("WebKit extension inspection requires iOS 18.4.") }
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let bundle = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("SafariReleasePage.appex")))
        let page = try await WKWebExtension(appExtensionBundle: bundle)
        XCTAssertEqual(page.displayName, "StopSpoiler Freigabe")
        XCTAssertTrue(page.hasBackgroundContent)
        XCTAssertTrue(page.errors.isEmpty, "\(page.errors)")
    }

    @MainActor
    func testWebKitCompilesScopedAndReleasedRules() async throws {
        for domains: Set<String> in [["sky.de", "the-race.com"], []] {
            let data = try SafariRules.data(for: domains)
            let rules = try XCTUnwrap(String(data: data, encoding: .utf8))
            let compiled = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "StopSpoiler-Test", encodedContentRuleList: rules)
            XCTAssertNotNil(compiled)
            if domains.contains("sky.de") {
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
                let triggers = json.compactMap { ($0["trigger"] as? [String: Any])?["url-filter"] as? String }
                let expressions = try triggers.map { try NSRegularExpression(pattern: $0, options: .caseInsensitive) }
                func matches(_ url: String) -> Bool {
                    expressions.contains { $0.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil }
                }
                XCTAssertTrue(matches("https://news.sky.de:443/sport"))
                XCTAssertTrue(matches("https://sky.de/"))
                XCTAssertFalse(matches("https://sky.de.example.org/"))
                XCTAssertFalse(matches("https://example.org/sky.de"))
                XCTAssertFalse(matches("https://sky.de:password@example.org/"))
            }
        }
    }

    func testInvalidCatalogIsRejected() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "test", withExtension: "json"))
        let json = try String(contentsOf: url, encoding: .utf8)
        for replacement in ["https://example.org", "*", "broken domain"] {
            XCTAssertThrowsError(try Catalog.read(Data(json.replacingOccurrences(of: "\"example.org\"", with: "\"\(replacement)\"").utf8)))
        }
        XCTAssertThrowsError(try Catalog.read(Data(json.replacingOccurrences(of: "test-race", with: "test-quali").utf8)))
    }
}
