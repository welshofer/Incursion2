import XCTest
@testable import Incursion2

final class TankArenaBuildCapabilityTests: XCTestCase {
    func testPackagedBuildsRequireBothDeclaredCapabilityAndSignedEntitlement() {
        XCTAssertEqual(TankArenaBuildCapability.resolve(channel: "local", declaredGameCenter: false, signedGameCenter: false), .localTest)
        XCTAssertEqual(TankArenaBuildCapability.resolve(channel: "direct", declaredGameCenter: false, signedGameCenter: false), .directSolo)
        XCTAssertEqual(TankArenaBuildCapability.resolve(channel: "testflight", declaredGameCenter: true, signedGameCenter: true), .signedFriends)
        for (declared, signed) in [(true, false), (false, true), (false, false)] {
            XCTAssertFalse(TankArenaBuildCapability.resolve(channel: "testflight", declaredGameCenter: declared, signedGameCenter: signed).supportsMultiplayer)
        }
        XCTAssertFalse(TankArenaBuildCapability.resolve(channel: "local", declaredGameCenter: true, signedGameCenter: true).supportsMultiplayer)
        XCTAssertFalse(TankArenaBuildCapability.resolve(channel: "testflight", declaredGameCenter: nil, signedGameCenter: true).supportsMultiplayer)
    }
    func testSignedDevelopmentRemainsSupportedAndUnsignedBuildDoesNotOfferRetries() {
        XCTAssertEqual(TankArenaBuildCapability.resolve(channel: nil, declaredGameCenter: nil, signedGameCenter: true), .signedDevelopment)
        XCTAssertEqual(TankArenaBuildCapability.resolve(channel: nil, declaredGameCenter: nil, signedGameCenter: false), .localTest)
        XCTAssertFalse(TankArenaBuildCapability.resolve(channel: "direct", declaredGameCenter: true, signedGameCenter: true).supportsMultiplayer)
    }
}
