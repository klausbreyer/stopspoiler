import XCTest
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
        state.advance(to: race.endsAt.addingTimeInterval(86400))
        XCTAssertEqual(state.active.count, 2)
        state.catalog.sports.removeAll()
        state = try JSONDecoder().decode(ProtectionState.self, from: JSONEncoder().encode(state))
        state.release("test/" + quali.id)
        XCTAssertEqual(state.active.map(\.domains), [["example.org"]])
        state.catalog = try fixture()
        state.advance(to: race.endsAt)
        XCTAssertEqual(state.active.map(\.event.id), [race.id])
        state.disable("test")
        XCTAssertTrue(state.active.isEmpty)
        XCTAssertTrue(state.enabledSince.isEmpty)
    }

    func testReleaseBeforeRaceRearmsAtRaceStart() throws {
        var state = ProtectionState(catalog: try fixture())
        let events = state.catalog.sports[0].events
        state.enable("test", at: events[0].startsAt)
        state.advance(to: events[0].endsAt)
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
        state.advance(to: events[0].endsAt)
        state.release("test/test-quali")
        XCTAssertEqual(try plannedStart(at: events[0].endsAt), events[1].startsAt)
        state.disable("test")
        XCTAssertTrue(Runtime.plannedSchedules(state, at: events[0].endsAt).isEmpty)
    }

    func testRefreshUpdatesActiveListWithoutDroppingRemovedSession() throws {
        var state = ProtectionState(catalog: try fixture())
        let start = state.catalog.sports[0].events[0].startsAt
        state.enable("test", at: start)
        state.advance(to: start)
        let sport = Sport(id: "test", name: "Test", domains: ["example.net"], apps: [], events: [])
        state.replaceCatalog(with: Catalog(version: 1, sports: [sport]))
        XCTAssertEqual(state.active.map(\.domains), [["example.net"]])
        XCTAssertEqual(state.active.map(\.event.id), ["test-quali"])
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
