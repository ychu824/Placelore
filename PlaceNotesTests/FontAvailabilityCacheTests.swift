import XCTest
@testable import PlaceNotes

final class FontAvailabilityCacheTests: XCTestCase {

    func testEachFontIsLookedUpOnce() {
        var lookups: [String] = []
        let cache = FontAvailabilityCache { name in
            lookups.append(name)
            return name == "Installed"
        }

        for _ in 0..<3 {
            XCTAssertTrue(cache.isAvailable("Installed"))
            XCTAssertFalse(cache.isAvailable("Missing"))
        }

        XCTAssertEqual(lookups, ["Installed", "Missing"])
    }
}
