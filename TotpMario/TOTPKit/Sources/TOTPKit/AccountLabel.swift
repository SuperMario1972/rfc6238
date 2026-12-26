import Foundation

/// Splits a label such as "Issuer:account". A separately given issuer wins over the prefix.
struct AccountLabel {
    let issuer: String
    let account: String

    init(_ label: String, issuer: String) {
        let parts = label.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let prefix = parts.count == 2 ? String(parts[0]) : ""
        self.issuer = (issuer.isEmpty ? prefix : issuer).trimmingCharacters(in: .whitespaces)
        account = String(parts.last ?? "").trimmingCharacters(in: .whitespaces)
    }
}
