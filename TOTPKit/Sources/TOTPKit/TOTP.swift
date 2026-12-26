import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

public enum OTPAlgorithm: String, Codable, CaseIterable, Sendable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"

    func hmac(_ message: Data, key: Data) -> [UInt8] {
        let key = SymmetricKey(data: key)
        switch self {
        case .sha1: return Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: return Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: return Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
    }
}

/// HMAC-based one-time password, RFC 4226.
public enum HOTP {
    public static func code(
        secret: Data,
        counter: UInt64,
        digits: Int = 6,
        algorithm: OTPAlgorithm = .sha1
    ) -> String {
        precondition(TOTP.supportedDigits.contains(digits), "digits must be 6, 7 or 8")

        let message = withUnsafeBytes(of: counter.bigEndian) { Data($0) }
        let mac = algorithm.hmac(message, key: secret)

        // Dynamic truncation, RFC 4226 section 5.3.
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let binary = UInt32(mac[offset] & 0x7f) << 24
            | UInt32(mac[offset + 1]) << 16
            | UInt32(mac[offset + 2]) << 8
            | UInt32(mac[offset + 3])

        let modulus = (0..<digits).reduce(UInt32(1)) { value, _ in value * 10 }
        let code = String(binary % modulus)
        return String(repeating: "0", count: digits - code.count) + code
    }
}

/// Time-based one-time password, RFC 6238, with T0 = 0.
public struct TOTP: Codable, Hashable, Sendable {
    public static let supportedDigits = 6...8
    /// One second to one day.
    public static let supportedPeriods = 1...86_400

    public let secret: Data
    public let algorithm: OTPAlgorithm
    public let digits: Int
    public let period: Int

    /// Returns nil when the secret is empty, or the digits or period are out of range.
    public init?(secret: Data, algorithm: OTPAlgorithm = .sha1, digits: Int = 6, period: Int = 30) {
        guard !secret.isEmpty,
              Self.supportedDigits.contains(digits),
              Self.supportedPeriods.contains(period) else { return nil }
        self.secret = secret
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
    }

    public func code(at date: Date = Date()) -> String {
        HOTP.code(
            secret: secret,
            counter: Self.seconds(at: date) / UInt64(period),
            digits: digits,
            algorithm: algorithm
        )
    }

    /// Whole seconds until the code changes, from `period` down to 1.
    public func secondsRemaining(at date: Date = Date()) -> Int {
        period - Int(Self.seconds(at: date) % UInt64(period))
    }

    private static func seconds(at date: Date) -> UInt64 {
        UInt64(max(0, date.timeIntervalSince1970))
    }
}
