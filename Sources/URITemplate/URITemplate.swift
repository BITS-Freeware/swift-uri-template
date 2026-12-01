import Foundation

/// A URI Template (RFC 6570). Parse and expand; matching arrives in M6.
public struct URITemplate {
    public let template: String

    public init(_ template: String) {
        self.template = template
    }

    /// Expands the template with the given variables.
    ///
    /// M0 placeholder: returns the unexpanded template. Real expansion
    /// arrives in M3 (levels 1-2) and M4 (levels 3-4).
    public func expand(_ values: [String: String]) -> String {
        template
    }
}
