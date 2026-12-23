// Percent-encoding for RFC 6570 expansion.
//
// RFC 6570 section 2.2 defines two character sets:
//   unreserved = ALPHA / DIGIT / "-" / "." / "_" / "~"
//   reserved   = gen-delims / sub-delims  (RFC 3986)
//
// Simple string expansion (level 1) percent-encodes every byte that is not
// unreserved. Reserved string expansion (level 2, `+`) and fragment expansion
// (level 2, `#`) additionally keep reserved characters as-is, and keep
// existing percent-encoded triplets (`%XX` where XX are hex digits) as-is so
// they are not double-encoded.

/// The unreserved character set (RFC 6570 section 2.2 / RFC 3986).
func isUnreserved(_ byte: UInt8) -> Bool {
    if byte >= 0x41 && byte <= 0x5A { return true } // A-Z
    if byte >= 0x61 && byte <= 0x7A { return true } // a-z
    if byte >= 0x30 && byte <= 0x39 { return true } // 0-9
    switch byte {
    case 0x2D: return true // -
    case 0x2E: return true // .
    case 0x5F: return true // _
    case 0x7E: return true // ~
    default: return false
    }
}

/// The reserved character set (RFC 3986).
func isReserved(_ byte: UInt8) -> Bool {
    switch byte {
    // gen-delims
    case 0x3A, 0x2F, 0x3F, 0x23, 0x5B, 0x5D, 0x40: return true // : / ? # [ ] @
    // sub-delims
    case 0x21, 0x24, 0x26, 0x27, 0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x3B, 0x3D:
        return true // ! $ & ' ( ) * + , ; =
    default: return false
    }
}

/// True if the byte is an ASCII hex digit (0-9, A-F, a-f).
func isHexDigit(_ byte: UInt8) -> Bool {
    if byte >= 0x30 && byte <= 0x39 { return true } // 0-9
    if byte >= 0x41 && byte <= 0x46 { return true } // A-F
    if byte >= 0x61 && byte <= 0x66 { return true } // a-f
    return false
}

private let upperHex: [UInt8] = Array("0123456789ABCDEF".utf8)

/// Percent-encodes a string per RFC 6570.
///
/// - Parameters:
///   - s: The value to encode.
///   - keepReserved: If true, reserved characters are kept as-is (reserved /
///     fragment expansion). If false, only unreserved characters are kept
///     (simple string expansion).
///   - keepTriplets: If true, existing percent-encoded triplets (`%XX` where
///     XX are hex digits) are kept as-is so they are not double-encoded.
///     This is used for reserved and fragment expansion.
func percentEncode(_ s: String, keepReserved: Bool, keepTriplets: Bool) -> String {
    let bytes = Array(s.utf8)
    let n = bytes.count
    var out: [UInt8] = []
    out.reserveCapacity(n)
    var i = 0
    while i < n {
        let b = bytes[i]
        if isUnreserved(b) || (keepReserved && isReserved(b)) {
            out.append(b)
            i += 1
        } else if keepTriplets && b == 0x25 // '%'
            && i + 2 < n
            && isHexDigit(bytes[i + 1])
            && isHexDigit(bytes[i + 2]) {
            // Keep the existing percent-encoded triplet as-is.
            out.append(contentsOf: bytes[i...(i + 2)])
            i += 3
        } else {
            out.append(0x25)
            out.append(upperHex[Int(b >> 4)])
            out.append(upperHex[Int(b & 0x0F)])
            i += 1
        }
    }
    return String(decoding: out, as: UTF8.self)
}

/// The first `count` characters of `s` for a prefix modifier (RFC 6570
/// section 2.4.1 counts Unicode code points, not grapheme clusters).
///
/// With `keepTriplets` (reserved and fragment expansion), percent-encoded
/// triplets in the value are copied to the result, so the ones that together
/// encode a code point count as that one character and are never split
/// (section 3.2.1).
func prefixOfCharacters(_ s: String, _ count: Int, keepTriplets: Bool) -> String {
    let scalars = s.unicodeScalars
    var end = scalars.startIndex
    for _ in 0..<count {
        guard end < scalars.endIndex else { return s }
        end = keepTriplets ? endOfTriplets(in: scalars, at: end) ?? scalars.index(after: end)
            : scalars.index(after: end)
    }
    return String(scalars[..<end])
}

/// The number of characters in `s`, counted as `prefixOfCharacters` does.
func countOfCharacters(_ s: String, keepTriplets: Bool) -> Int {
    let scalars = s.unicodeScalars
    guard keepTriplets else { return scalars.count }
    var count = 0
    var i = scalars.startIndex
    while i < scalars.endIndex {
        i = endOfTriplets(in: scalars, at: i) ?? scalars.index(after: i)
        count += 1
    }
    return count
}

/// The end of the triplets at `start` that encode one code point, or of the
/// single triplet there when it isn't part of valid UTF-8. `nil` when there
/// is no triplet at `start`.
private func endOfTriplets(in s: String.UnicodeScalarView, at start: String.Index) -> String.Index? {
    var i = start
    func nextByte() -> UInt8? {
        guard i < s.endIndex, s[i] == "%" else { return nil }
        let digits = s[s.index(after: i)...].prefix(2)
        guard digits.count == 2, let high = digits.first, let low = digits.last,
              high.isASCII, low.isASCII,
              let h = hexValue(UInt8(high.value)), let l = hexValue(UInt8(low.value)) else { return nil }
        i = digits.endIndex
        return h << 4 | l
    }
    guard let first = nextByte() else { return nil }
    let single = i
    let length = first >= 0xF0 ? 4 : first >= 0xE0 ? 3 : first >= 0xC0 ? 2 : 1
    var bytes = [first]
    while bytes.count < length {
        guard let byte = nextByte() else { return single }
        bytes.append(byte)
    }
    return isValidUTF8(bytes) ? i : single
}
