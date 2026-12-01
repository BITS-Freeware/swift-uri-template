import Foundation

/// A variable value for expansion (RFC 6570 section 2.3).
///
/// M1 introduces the minimal shape needed by the parser's expansion guard
/// (distinguishing composite values). M2 adds the literal conformances and
/// the undefined value.
/// One name/value pair of an associative-array value.
public struct AssocEntry: Equatable {
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

public enum Value: Equatable {
    case string(String)
    case list([String])
    case assoc([AssocEntry])

    /// True for list and associative-array values.
    public var isComposite: Bool {
        switch self {
        case .string: return false
        case .list, .assoc: return true
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
}
