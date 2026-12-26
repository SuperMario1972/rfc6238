import Foundation
import XCTest
@testable import TOTPKit

final class TOTPKitTests: XCTestCase {
    // RFC 4226, Appendix D.
    func testHOTPVectors() {
        let secret = Data("12345678901234567890".utf8)
        let expected = [
            "755224", "287082", "359152", "969429", "338314",
            "254676", "287922", "162583", "399871", "520489"
        ]
        for (counter, code) in expected.enumerated() {
            XCTAssertEqual(HOTP.code(secret: secret, counter: UInt64(counter)), code)
        }
    }

    // RFC 6238, Appendix B. The SHA-256 and SHA-512 seeds are 32 and 64 bytes long (erratum 2866).
    func testTOTPVectors() throws {
        let digits = "1234567890"
        let seeds: [OTPAlgorithm: String] = [
            .sha1: String(repeating: digits, count: 2),
            .sha256: String(repeating: digits, count: 3) + "12",
            .sha512: String(repeating: digits, count: 6) + "1234"
        ]
        let vectors: [(TimeInterval, String, String, String)] = [
            (59, "94287082", "46119246", "90693936"),
            (1_111_111_109, "07081804", "68084774", "25091201"),
            (1_111_111_111, "14050471", "67062674", "99943326"),
            (1_234_567_890, "89005924", "91819424", "93441116"),
            (2_000_000_000, "69279037", "90698825", "38618901"),
            (20_000_000_000, "65353130", "77737706", "47863826")
        ]
        for (time, sha1, sha256, sha512) in vectors {
            for (algorithm, expected) in [(OTPAlgorithm.sha1, sha1), (.sha256, sha256), (.sha512, sha512)] {
                let seed = Data(try XCTUnwrap(seeds[algorithm]).utf8)
                let totp = try XCTUnwrap(TOTP(secret: seed, algorithm: algorithm, digits: 8))
                XCTAssertEqual(totp.code(at: Date(timeIntervalSince1970: time)), expected, "\(algorithm) \(time)")
            }
        }
    }

    func testSecondsRemaining() throws {
        let totp = try XCTUnwrap(TOTP(secret: Data([1])))
        XCTAssertEqual(totp.secondsRemaining(at: Date(timeIntervalSince1970: 0)), 30)
        XCTAssertEqual(totp.secondsRemaining(at: Date(timeIntervalSince1970: 29.9)), 1)
        XCTAssertEqual(totp.secondsRemaining(at: Date(timeIntervalSince1970: 30)), 30)
    }

    func testRejectsBadParameters() {
        XCTAssertNil(TOTP(secret: Data()))
        XCTAssertNil(TOTP(secret: Data([1]), digits: 5))
        XCTAssertNil(TOTP(secret: Data([1]), period: 0))
    }

    // RFC 4648, section 10.
    func testBase32Vectors() {
        let vectors = [
            "": "", "MY======": "f", "MZXQ====": "fo", "MZXW6===": "foo",
            "MZXW6YQ=": "foob", "MZXW6YTB": "fooba", "MZXW6YTBOI======": "foobar"
        ]
        for (encoded, decoded) in vectors {
            XCTAssertEqual(Base32.decode(encoded), Data(decoded.utf8), encoded)
        }
    }

    func testBase32Leniency() {
        XCTAssertEqual(Base32.decode("mzxw 6ytb-oi"), Data("foobar".utf8))
        XCTAssertNil(Base32.decode("MZXW1"))
        XCTAssertNil(Base32.decode("MZX"))
        XCTAssertNil(Base32.decode("MZ=XW6YT"))
    }

    func testFullURI() throws {
        let uri = try OTPAuthURI(
            "otpauth://totp/ACME%20Co:john@example.com?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
                + "&issuer=ACME%20Co&algorithm=SHA1&digits=8&period=30"
        )
        XCTAssertEqual(uri.issuer, "ACME Co")
        XCTAssertEqual(uri.account, "john@example.com")
        XCTAssertEqual(uri.totp.code(at: Date(timeIntervalSince1970: 59)), "94287082")
    }

    func testURIDefaultsAndLabels() throws {
        let plain = try OTPAuthURI("otpauth://totp/alice?secret=MZXW6YTB")
        XCTAssertEqual(plain.issuer, "")
        XCTAssertEqual(plain.account, "alice")
        XCTAssertEqual(plain.totp, TOTP(secret: Data("fooba".utf8)))

        let encodedColon = try OTPAuthURI("otpauth://totp/GitHub%3A%20alice?secret=MZXW6YTB")
        XCTAssertEqual(encodedColon.issuer, "GitHub")
        XCTAssertEqual(encodedColon.account, "alice")
    }

    func testURIErrors() {
        let cases: [(String, OTPAuthURI.ParseError)] = [
            ("https://example.com", .notAnOTPCode),
            ("hello world", .notAnOTPCode),
            ("", .notAnOTPCode),
            ("otpauth-migration://offline?data=abc", .googleAuthenticatorExport),
            ("otpauth://hotp/a?secret=MZXW6YTB&counter=1", .counterBased),
            ("otpauth://totp/a", .missingSecret),
            ("otpauth://totp/a?secret=!!!", .invalidSecret),
            ("otpauth://totp/a?secret=MZXW6YTB&algorithm=MD5", .unsupportedAlgorithm("MD5")),
            ("otpauth://totp/a?secret=MZXW6YTB&digits=99", .unsupportedDigits("99")),
            ("otpauth://totp/a?secret=MZXW6YTB&period=0", .unsupportedPeriod("0"))
        ]
        for (string, expected) in cases {
            XCTAssertThrowsError(try OTPAuthURI(string), string) { error in
                XCTAssertEqual(error as? OTPAuthURI.ParseError, expected, string)
            }
        }
    }
}
