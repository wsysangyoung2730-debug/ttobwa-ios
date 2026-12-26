import XCTest
@testable import Ttobwa

final class LockSessionTests: XCTestCase {
    func testEnablingNeedsSuccessfulAuthentication() throws {
        var session = LockSession(enabled: false)
        session.lock()
        XCTAssertFalse(session.locked)

        let cancelled = try XCTUnwrap(session.begin(.setEnabled(true)))
        session.finish(cancelled, authenticated: false)
        XCTAssertFalse(session.enabled)

        let accepted = try XCTUnwrap(session.begin(.setEnabled(true)))
        session.finish(accepted, authenticated: true)
        XCTAssertTrue(session.enabled)
        XCTAssertFalse(session.locked)
        session.lock()
        XCTAssertTrue(session.locked)
    }

    func testColdStartAndRetry() throws {
        var session = LockSession(enabled: true)
        XCTAssertTrue(session.locked)
        XCTAssertNil(session.begin(.setEnabled(false)))
        let first = try XCTUnwrap(session.begin(.unlock))
        XCTAssertNil(session.begin(.unlock))
        session.finish(first, authenticated: false)
        XCTAssertTrue(session.locked)
        let second = try XCTUnwrap(session.begin(.unlock))
        session.finish(second, authenticated: true)
        XCTAssertFalse(session.locked)
        XCTAssertTrue(session.enabled)
    }

    func testBackgroundInvalidatesOldUnlockRequest() throws {
        var session = LockSession(enabled: true)
        let stale = try XCTUnwrap(session.begin(.unlock))
        session.lock()
        let current = try XCTUnwrap(session.begin(.unlock))
        session.finish(stale, authenticated: true)
        XCTAssertTrue(session.locked)
        XCTAssertEqual(session.requestID, current)
        session.finish(current, authenticated: true)
        XCTAssertFalse(session.locked)
    }

    func testDisablingRequiresFreshAuthentication() throws {
        var session = LockSession(enabled: true)
        let unlock = try XCTUnwrap(session.begin(.unlock))
        session.finish(unlock, authenticated: true)
        let cancelled = try XCTUnwrap(session.begin(.setEnabled(false)))
        session.finish(cancelled, authenticated: false)
        XCTAssertTrue(session.enabled)
        let accepted = try XCTUnwrap(session.begin(.setEnabled(false)))
        session.finish(accepted, authenticated: true)
        session.lock()
        XCTAssertFalse(session.enabled)
        XCTAssertFalse(session.locked)
    }
}
