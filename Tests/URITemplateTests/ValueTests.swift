import XCTest
@testable import URITemplate

/// M2: the Value type — each kind, the literal conformances, and the
/// undefined / empty distinction (RFC 6570 section 2.3).
final class ValueTests: XCTestCase {

    // MARK: - Kinds

    func testStringKind() {
        let v = URITemplate.Value.string("hello")
        XCTAssertEqual(v, .string("hello"))
        XCTAssertEqual(v.stringValue, "hello")
        XCTAssertFalse(v.isComposite)
        XCTAssertFalse(v.isUndefined)
    }

    func testListKind() {
        let v = URITemplate.Value.list(["a", "b"])
        XCTAssertEqual(v, .list(["a", "b"]))
        XCTAssertNil(v.stringValue)
        XCTAssertTrue(v.isComposite)
        XCTAssertFalse(v.isUndefined)
    }

    func testAssocKindKeepsPairOrder() {
        let v = URITemplate.Value.assoc([
            AssocEntry(name: "b", value: "2"),
            AssocEntry(name: "a", value: "1"),
        ])
        XCTAssertEqual(v, .assoc([
            AssocEntry(name: "b", value: "2"),
            AssocEntry(name: "a", value: "1"),
        ]))
        XCTAssertNil(v.stringValue)
        XCTAssertTrue(v.isComposite)
        XCTAssertFalse(v.isUndefined)
        // Pair order is preserved.
        if case .assoc(let entries) = v {
            XCTAssertEqual(entries.map { $0.name }, ["b", "a"])
        } else {
            XCTFail("expected an associative-array value")
        }
    }

    func testUndefinedKind() {
        let v = URITemplate.Value.undefined
        XCTAssertNil(v.stringValue)
        XCTAssertFalse(v.isComposite)
        XCTAssertTrue(v.isUndefined)
    }

    // MARK: - Empty list / empty assoc are undefined (RFC 6570 2.3)

    func testEmptyListIsUndefined() {
        let v = URITemplate.Value.list([])
        XCTAssertTrue(v.isUndefined)
        XCTAssertTrue(v.isComposite)
        // Distinct from the explicit undefined case.
        XCTAssertNotEqual(v, .undefined)
    }

    func testEmptyAssocIsUndefined() {
        let v = URITemplate.Value.assoc([])
        XCTAssertTrue(v.isUndefined)
        XCTAssertTrue(v.isComposite)
        XCTAssertNotEqual(v, .undefined)
    }

    func testEmptyStringIsDefined() {
        let v = URITemplate.Value.string("")
        XCTAssertFalse(v.isUndefined)
        XCTAssertEqual(v.stringValue, "")
    }

    // MARK: - Literal conformances

    func testStringLiteral() {
        let v: URITemplate.Value = "hello"
        XCTAssertEqual(v, .string("hello"))
    }

    func testArrayLiteral() {
        let v: URITemplate.Value = ["a", "b"]
        XCTAssertEqual(v, .list(["a", "b"]))
    }

    func testDictionaryLiteralKeepsPairOrder() {
        let v: URITemplate.Value = ["b": "2", "a": "1"]
        XCTAssertEqual(v, .assoc([
            AssocEntry(name: "b", value: "2"),
            AssocEntry(name: "a", value: "1"),
        ]))
    }
}
