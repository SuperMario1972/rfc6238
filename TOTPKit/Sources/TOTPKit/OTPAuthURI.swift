import Foundation

/// The content of a 2FA setup QR code:
/// `otpauth://totp/Issuer:account?secret=BASE32&issuer=Issuer&algorithm=SHA1&digits=6&period=30`
public struct OTPAuthURI: Hashable, Sendable {
    public enum ParseError: Error, Equatable, LocalizedError {
        case notAnOTPCode
        case googleAuthenticatorExport
        case counterBased
        case missingSecret
        case invalidSecret
        case unsupportedAlgorithm(String)
        case unsupportedDigits(String)
        case unsupportedPeriod(String)

        public var errorDescription: String? {
            switch self {
            case .notAnOTPCode:
                return "This QR code is not a two-factor setup code."
            case .googleAuthenticatorExport:
                return "Google Authenticator export codes are not supported. Scan the service's original code."
            case .counterBased:
                return "Counter-based (HOTP) codes are not supported."
            case .missingSecret:
                return "This setup code has no secret."
            case .invalidSecret:
                return "The secret is not valid Base32."
            case .unsupportedAlgorithm(let value):
                return "Unsupported algorithm: \(value)."
            case .unsupportedDigits(let value):
                return "Unsupported number of digits: \(value)."
            case .unsupportedPeriod(let value):
                return "Unsupported period: \(value)."
            }
        }
    }

    public let issuer: String
    public let account: String
    public let totp: TOTP

    public init(_ string: String) throws {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed) else { throw ParseError.notAnOTPCode }

        switch components.scheme?.lowercased() {
        case "otpauth": break
        case "otpauth-migration": throw ParseError.googleAuthenticatorExport
        default: throw ParseError.notAnOTPCode
        }
        switch components.host?.lowercased() {
        case "totp": break
        case "hotp": throw ParseError.counterBased
        default: throw ParseError.notAnOTPCode
        }

        func parameter(_ name: String) -> String? {
            components.queryItems?.first { $0.name.lowercased() == name }?.value
        }

        guard let secretText = parameter("secret"), !secretText.isEmpty else {
            throw ParseError.missingSecret
        }
        guard let secret = Base32.decode(secretText), !secret.isEmpty else {
            throw ParseError.invalidSecret
        }

        var algorithm = OTPAlgorithm.sha1
        if let value = parameter("algorithm") {
            let name = value.uppercased().replacingOccurrences(of: "-", with: "")
            guard let parsed = OTPAlgorithm(rawValue: name) else {
                throw ParseError.unsupportedAlgorithm(value)
            }
            algorithm = parsed
        }

        var digits = 6
        if let value = parameter("digits") {
            guard let parsed = Int(value), TOTP.supportedDigits.contains(parsed) else {
                throw ParseError.unsupportedDigits(value)
            }
            digits = parsed
        }

        var period = 30
        if let value = parameter("period") {
            guard let parsed = Int(value), TOTP.supportedPeriods.contains(parsed) else {
                throw ParseError.unsupportedPeriod(value)
            }
            period = parsed
        }

        guard let totp = TOTP(secret: secret, algorithm: algorithm, digits: digits, period: period) else {
            throw ParseError.invalidSecret
        }
        self.totp = totp

        // The label is "Issuer:account" or just "account". The issuer parameter wins over the prefix.
        let label = components.path.drop { $0 == "/" }
        let parts = label.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let prefix = parts.count == 2 ? String(parts[0]) : ""
        let issuerParameter = parameter("issuer") ?? ""
        issuer = (issuerParameter.isEmpty ? prefix : issuerParameter)
            .trimmingCharacters(in: .whitespaces)
        account = String(parts.last ?? "").trimmingCharacters(in: .whitespaces)
    }
}
