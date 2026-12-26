import Foundation

/// One QR code from Google Authenticator's "Transfer accounts > Export accounts" screen:
/// `otpauth-migration://offline?data=BASE64`, where the data is a Protocol Buffers message.
///
/// Google has not published the format. The field numbers below are the ones open-source importers use.
/// A large export is split over several QR codes that share a `batchID`.
public struct GoogleAuthenticatorExport: Hashable, Sendable {
    public struct Account: Hashable, Sendable {
        public let issuer: String
        public let name: String
        public let totp: TOTP
    }

    public enum ParseError: Error, Equatable, LocalizedError {
        case notAnExport
        case damaged

        public var errorDescription: String? {
            switch self {
            case .notAnExport: return "This QR code is not a Google Authenticator export."
            case .damaged: return "This Google Authenticator export could not be read."
            }
        }
    }

    public let accounts: [Account]
    /// Names of accounts that are not TOTP, or that use settings this library does not support.
    public let skippedNames: [String]
    public let batchID: Int
    /// Position of this QR code in the export, from 0.
    public let batchIndex: Int
    /// Number of QR codes in the export, at least 1.
    public let batchCount: Int

    public static func isExport(_ string: String) -> Bool {
        string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("otpauth-migration:")
    }

    public init(_ string: String) throws {
        guard Self.isExport(string),
              let components = URLComponents(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              let base64 = components.queryItems?.first(where: { $0.name == "data" })?.value,
              // A "+" that was not escaped may have been turned into a space on the way here.
              let data = Data(base64Encoded: base64.replacingOccurrences(of: " ", with: "+")) else {
            throw ParseError.notAnExport
        }

        var accounts: [Account] = []
        var skippedNames: [String] = []
        var batchCount = 1
        var batchIndex = 0
        var batchID = 0

        var reader = ProtobufReader(data)
        while let field = try reader.next() {
            switch (field.number, field.value) {
            case (1, .bytes(let message)):
                let entry = try Entry(message)
                if let totp = entry.totp {
                    accounts.append(Account(issuer: entry.label.issuer, name: entry.label.account, totp: totp))
                } else {
                    skippedNames.append(entry.displayName)
                }
            case (3, .varint(let value)): batchCount = Int(Int32(truncatingIfNeeded: value))
            case (4, .varint(let value)): batchIndex = Int(Int32(truncatingIfNeeded: value))
            case (5, .varint(let value)): batchID = Int(Int32(truncatingIfNeeded: value))
            default: break
            }
        }

        self.accounts = accounts
        self.skippedNames = skippedNames
        self.batchCount = max(1, batchCount)
        self.batchIndex = batchIndex
        self.batchID = batchID
        guard (0..<self.batchCount).contains(batchIndex) else { throw ParseError.damaged }
    }

    private struct Entry {
        var secret = Data()
        var name = ""
        var issuer = ""
        var algorithm: UInt64 = 0
        var digits: UInt64 = 0
        var type: UInt64 = 0

        init(_ message: Data) throws {
            var reader = ProtobufReader(message)
            while let field = try reader.next() {
                switch (field.number, field.value) {
                case (1, .bytes(let value)): secret = value
                case (2, .bytes(let value)): name = String(decoding: value, as: UTF8.self)
                case (3, .bytes(let value)): issuer = String(decoding: value, as: UTF8.self)
                case (4, .varint(let value)): algorithm = value
                case (5, .varint(let value)): digits = value
                case (6, .varint(let value)): type = value
                default: break
                }
            }
        }

        var label: AccountLabel { AccountLabel(name, issuer: issuer) }

        var displayName: String {
            [label.issuer, label.account].filter { !$0.isEmpty }.joined(separator: ": ")
        }

        /// Nil for counter-based accounts and unsupported settings. Exports always use a 30 second period.
        var totp: TOTP? {
            guard type == 2 else { return nil }

            let algorithms: [UInt64: OTPAlgorithm] = [0: .sha1, 1: .sha1, 2: .sha256, 3: .sha512]
            let digitCounts: [UInt64: Int] = [0: 6, 1: 6, 2: 8]
            guard let algorithm = algorithms[algorithm], let digits = digitCounts[digits] else { return nil }
            return TOTP(secret: secret, algorithm: algorithm, digits: digits)
        }
    }
}

/// Reads the fields of one Protocol Buffers message, in order.
private struct ProtobufReader {
    enum Value {
        case varint(UInt64)
        case bytes(Data)
        /// A fixed-size number. The export format has none, so the content is dropped.
        case fixed
    }

    private let bytes: [UInt8]
    private var position = 0

    init(_ data: Data) {
        bytes = Array(data)
    }

    mutating func next() throws -> (number: UInt64, value: Value)? {
        guard position < bytes.count else { return nil }

        let tag = try readVarint()
        switch tag & 7 {
        case 0:
            return (tag >> 3, .varint(try readVarint()))
        case 1:
            _ = try readBytes(count: 8)
            return (tag >> 3, .fixed)
        case 2:
            return (tag >> 3, .bytes(try readBytes(count: readVarint())))
        case 5:
            _ = try readBytes(count: 4)
            return (tag >> 3, .fixed)
        default:
            throw GoogleAuthenticatorExport.ParseError.damaged
        }
    }

    private mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 70, by: 7) {
            guard position < bytes.count else { break }
            let byte = bytes[position]
            position += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return result }
        }
        throw GoogleAuthenticatorExport.ParseError.damaged
    }

    private mutating func readBytes(count: UInt64) throws -> Data {
        guard count <= UInt64(bytes.count - position) else {
            throw GoogleAuthenticatorExport.ParseError.damaged
        }
        let end = position + Int(count)
        defer { position = end }
        return Data(bytes[position..<end])
    }
}
