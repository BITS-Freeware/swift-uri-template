// Percent-decoding for matching.

/// How matched text is percent-decoded.
enum DecodeMode {
    /// Decode every `%XX` triplet.
    case full
    /// For `+` and `#`, which keep triplets: decode only triplets that
    /// expansion would write back the same way (bytes it percent-encodes),
    /// and keep the rest as text, so the value re-expands to what was read.
    case keepReproducible
}

extension MatchEngine {
    /// Decodes matched text, or `nil` when the decoded bytes are not UTF-8.
    func decode(_ s: ArraySlice<UInt8>, _ mode: DecodeMode) -> String? {
        var out: [UInt8] = []
        out.reserveCapacity(s.count)
        var run: [UInt8] = []      // decoded non-ASCII bytes not yet written
        var runText: [UInt8] = []  // the same bytes as triplets
        func flushRun() -> Bool {
            if run.isEmpty { return true }
            if isValidUTF8(run) {
                out.append(contentsOf: run)
            } else if mode == .keepReproducible {
                out.append(contentsOf: runText)
            } else {
                return false
            }
            run.removeAll(keepingCapacity: true)
            runText.removeAll(keepingCapacity: true)
            return true
        }
        var i = s.startIndex
        while i < s.endIndex {
            let b = s[i]
            guard b == 0x25, i + 2 < s.endIndex, let hi = hexValue(s[i + 1]), let lo = hexValue(s[i + 2]) else {
                guard flushRun() else { return nil }
                out.append(b)
                i += 1
                continue
            }
            let byte = hi << 4 | lo
            if byte >= 0x80 {
                run.append(byte)
                runText.append(contentsOf: s[i...(i + 2)])
            } else {
                guard flushRun() else { return nil }
                if mode == .keepReproducible && (isUnreserved(byte) || isReserved(byte) || byte == 0x25) {
                    out.append(contentsOf: s[i...(i + 2)])
                } else {
                    out.append(byte)
                }
            }
            i += 3
        }
        guard flushRun() else { return nil }
        return String(decoding: out, as: UTF8.self)
    }
}

/// True when `bytes` is well-formed UTF-8.
func isValidUTF8(_ bytes: [UInt8]) -> Bool {
    var it = bytes.makeIterator()
    var codec = UTF8()
    while true {
        switch codec.decode(&it) {
        case .scalarValue: continue
        case .emptyInput: return true
        case .error: return false
        }
    }
}

/// The numeric value of an ASCII hex digit, or `nil` if not a hex digit.
func hexValue(_ b: UInt8) -> UInt8? {
    switch b {
    case 0x30...0x39: return b - 0x30       // '0'...'9'
    case 0x41...0x46: return b - 0x41 + 10  // 'A'...'F'
    case 0x61...0x66: return b - 0x61 + 10  // 'a'...'f'
    default: return nil
    }
}
