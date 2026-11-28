import XCTest
@testable import RemoDeckCore

final class UpdateCheckTests: XCTestCase {
    func test_semverComparison() {
        XCTAssertTrue(UpdateCheck.isNewer(remote: "1.0.10", current: "1.0.9"))
        XCTAssertFalse(UpdateCheck.isNewer(remote: "1.0.0", current: "1.0.0"))
        XCTAssertFalse(UpdateCheck.isNewer(remote: "1.0.9", current: "1.0.10"))
        XCTAssertTrue(UpdateCheck.isNewer(remote: "1.1", current: "1.0.9"))
        XCTAssertFalse(UpdateCheck.isNewer(remote: "1.0", current: "1.0.0"))
        XCTAssertTrue(UpdateCheck.isNewer(remote: "2.0.0", current: "1.9.9"))
    }

    func test_garbageVersionIsNeverNewer() {
        XCTAssertFalse(UpdateCheck.isNewer(remote: "abc", current: "1.0.0"))
        XCTAssertFalse(UpdateCheck.isNewer(remote: "", current: "1.0.0"))
        XCTAssertFalse(UpdateCheck.isNewer(remote: "1.0.1", current: "x"))
    }

    func test_parsesVersionJSON() throws {
        let json = #"{"mac":{"version":"1.0.1","url":"https://remodeck.vercel.app/RemoDeck.dmg"}}"#
        let r = try UpdateCheck.parse(Data(json.utf8))
        XCTAssertEqual(r.version, "1.0.1")
        XCTAssertEqual(r.url, URL(string: "https://remodeck.vercel.app/RemoDeck.dmg"))
    }

    func test_rejectsNonHTTPSAndMalformed() {
        for json in [#"{"mac":{"version":"1.0.1","url":"http://example.com/a"}}"#,
                     #"{"mac":{"version":"1.0.1","url":"file:///etc/passwd"}}"#,
                     #"{"mac":{"version":"1.0.1","url":"javascript:alert(1)"}}"#,
                     #"{"mac":{"version":"1.0.1"}}"#,
                     #"{"ios":{}}"#, "nope"] {
            XCTAssertThrowsError(try UpdateCheck.parse(Data(json.utf8)), json)
        }
    }
}
