import XCTest
@testable import ShopliveUIKit

final class ShopliveUIKitTests: XCTestCase {
    func testVersionIsSet() {
        XCTAssertFalse(ShopliveUIKit.version.isEmpty)
    }
}
