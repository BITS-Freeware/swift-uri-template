import URITemplate
import XCTest

final class DeprecatedNamesTests: XCTestCase {
    @available(*, deprecated, message: "Tests the old names.")
    func testOldNamesAreAliases() {
        XCTAssert(Value.self == URITemplate.Value.self)
        XCTAssert(Operator.self == URITemplate.Operator.self)
    }
}
