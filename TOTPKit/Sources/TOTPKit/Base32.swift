import Foundation

/// Base32 decoding, RFC 4648 section 6.
public enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".utf8)

    /// Accepts lowercase, missing padding, and the spaces or dashes services add for readability.
    /// Returns nil for any other character or an impossible length.
    public static func decode(_ string: String) -> Data? {
        var characters = Array(string.uppercased().utf8.filter { byte in
            byte != UInt8(ascii: " ") && byte != UInt8(ascii: "-")
        })
        while characters.last == UInt8(ascii: "=") { characters.removeLast() }

        // 1, 3 or 6 leftover characters cannot encode whole bytes.
        guard ![1, 3, 6].contains(characters.count % 8) else { return nil }

        var output = Data()
        var buffer: UInt32 = 0
        var bitCount = 0
        for character in characters {
            guard let value = alphabet.firstIndex(of: character) else { return nil }
            buffer = (buffer << 5) | UInt32(value)
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                output.append(UInt8(truncatingIfNeeded: buffer >> UInt32(bitCount)))
                buffer &= (1 << UInt32(bitCount)) - 1
            }
        }
        return output
    }
}
