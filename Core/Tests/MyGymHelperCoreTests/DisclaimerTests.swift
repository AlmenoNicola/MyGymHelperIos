import XCTest
@testable import MyGymHelperCore

/// Accettazione del disclaimer per versione (27 novembre 2026). Stessi casi di DisclaimerTests.kt.
final class DisclaimerTests: XCTestCase {
    func testCurrentVersion() {
        XCTAssertEqual(Disclaimer.version, "2026-11-27")
        XCTAssertEqual(Disclaimer.acceptedDefaultsKey, "disclaimer.accepted.v1")
        XCTAssertEqual(Disclaimer.acceptedVersionDefaultsKey, "disclaimer.acceptedVersion")
    }

    func testNeverAcceptedNeedsAcceptance() {
        XCTAssertTrue(Disclaimer.needsAcceptance(accepted: false, acceptedVersion: nil))
        XCTAssertTrue(Disclaimer.needsAcceptance(accepted: false, acceptedVersion: Disclaimer.version))
    }

    func testOlderOrMissingVersionNeedsAcceptanceAgain() {
        XCTAssertTrue(Disclaimer.needsAcceptance(accepted: true, acceptedVersion: nil))
        XCTAssertTrue(Disclaimer.needsAcceptance(accepted: true, acceptedVersion: ""))
        XCTAssertTrue(Disclaimer.needsAcceptance(accepted: true, acceptedVersion: "2026-10-20-bozza"))
    }

    func testCurrentVersionAcceptedIsEnough() {
        XCTAssertFalse(Disclaimer.needsAcceptance(accepted: true, acceptedVersion: Disclaimer.version))
    }
}
