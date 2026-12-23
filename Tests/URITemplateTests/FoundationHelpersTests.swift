import XCTest
import Foundation
@testable import URITemplate

/// M7: Foundation helpers — building values from `[String: String]` and
/// `Encodable`, and `URL`/`URLComponents` expansion.
final class FoundationHelpersTests: XCTestCase {

    struct Query: Encodable {
        let q: String
        let tags: [String]
        let page: Int
        let fresh: Bool
        let meta: [String: String]
    }

    // MARK: - Encodable -> values

    func testValuesFromEncodable() throws {
        let q = Query(q: "swift", tags: ["a", "b"], page: 3, fresh: true,
                      meta: ["k1": "v1", "k2": "v2"])
        let values = try URITemplate.Value.values(from: q)
        XCTAssertEqual(values["q"], .string("swift"))
        XCTAssertEqual(values["tags"], .list(["a", "b"]))
        XCTAssertEqual(values["page"], .string("3"))
        XCTAssertEqual(values["fresh"], .string("true"))
        // JSONEncoder does not guarantee dictionary key order, so compare the
        // assoc entries order-insensitively.
        let meta = values["meta"]?.assocValue ?? []
        assertEqualAsSet(meta.map { $0.name }, ["k1", "k2"])
        assertEqualAsSet(meta.map { $0.value }, ["v1", "v2"])
    }

    private func assertEqualAsSet<T: Equatable & Hashable>(
        _ a: [T], _ b: [T],
        file: StaticString = #file, line: UInt = #line
    ) {
        XCTAssertEqual(Set(a), Set(b), file: file, line: line)
    }

    func testValuesFromEncodableFractionalNumber() throws {
        struct F: Encodable { let x: Double }
        let values = try URITemplate.Value.values(from: F(x: 1.5))
        XCTAssertEqual(values["x"], .string("1.5"))
    }

    func testValuesFromEncodableNotAnObject() {
        // A top-level array is not an object.
        struct Wrap: Encodable {
            func encode(to encoder: Encoder) throws {
                var c = encoder.unkeyedContainer()
                try c.encode(1)
                try c.encode(2)
            }
        }
        XCTAssertThrowsError(try URITemplate.Value.values(from: Wrap())) {
            XCTAssertEqual($0 as? ValueError, .notAnObject)
        }
    }

    func testValuesFromEncodableNotRepresentable() {
        // A list inside a list is not representable.
        struct Bad: Encodable { let items: [[Int]] }
        XCTAssertThrowsError(try URITemplate.Value.values(from: Bad(items: [[1, 2]]))) {
            XCTAssertEqual($0 as? ValueError, .notRepresentable("items"))
        }
        // A nested object inside an assoc is not representable.
        struct BadAssoc: Encodable { let meta: [String: [Int]] }
        XCTAssertThrowsError(try URITemplate.Value.values(from: BadAssoc(meta: ["k": [1]]))) {
            XCTAssertEqual($0 as? ValueError, .notRepresentable("meta"))
        }
    }

    // MARK: - [String: String] expansion

    func testExpandWithStrings() throws {
        let t = try URITemplate("https://example.com/{path}/{id}")
        let s = try t.expand(with: ["path": "users", "id": "42"])
        XCTAssertEqual(s, "https://example.com/users/42")
    }

    // MARK: - URL and URLComponents

    func testExpandURL() throws {
        let t = try URITemplate("https://example.com/{path}")
        let url = try t.expandURL(with: ["path": .string("users")])
        XCTAssertEqual(url?.absoluteString, "https://example.com/users")
    }

    func testExpandURLNilWhenInvalid() throws {
        // Expands to a relative path, which is not an absolute URL.
        let t = try URITemplate("/{path}")
        let url = try t.expandURL(with: ["path": .string("users")])
        XCTAssertNil(url)
    }

    func testExpandComponents() throws {
        let t = try URITemplate("https://example.com/{path}?q={q}")
        let comps = try t.expandComponents(with: ["path": .string("search"),
                                                  "q": .string("swift")])
        XCTAssertEqual(comps?.host, "example.com")
        XCTAssertEqual(comps?.path, "/search")
        XCTAssertEqual(comps?.query, "q=swift")
    }
}
