import Combine
import Foundation
import TOTPKit

struct Account: Codable, Identifiable, Hashable {
    let id: UUID
    let issuer: String
    let name: String
    let totp: TOTP
    let createdAt: Date

    init(issuer: String, name: String, totp: TOTP) {
        id = UUID()
        self.issuer = issuer
        self.name = name
        self.totp = totp
        createdAt = Date()
    }

    var title: String { issuer.isEmpty ? name : issuer }
    var subtitle: String { issuer.isEmpty ? "" : name }
}

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var accounts: [Account] = []
    @Published var errorMessage: String?

    private let keychain = KeychainStorage(service: "TotpMario.accounts")

    init() {
        reload()
    }

    func reload() {
        do {
            let decoder = JSONDecoder()
            accounts = try keychain.loadAll()
                .map { try decoder.decode(Account.self, from: $0) }
                .sorted { $0.createdAt < $1.createdAt }
        } catch {
            errorMessage = "Could not load accounts: \(error.localizedDescription)"
        }
    }

    /// Does nothing when the same account and secret are already saved.
    func add(issuer: String, name: String, totp: TOTP) throws {
        let isDuplicate = accounts.contains {
            $0.issuer == issuer && $0.name == name && $0.totp == totp
        }
        guard !isDuplicate else { return }

        let account = Account(issuer: issuer, name: name, totp: totp)
        try keychain.save(JSONEncoder().encode(account), key: account.id.uuidString)
        accounts.append(account)
    }

    /// Parses the text of a QR code and saves the account it describes.
    func add(setupCode: String) throws {
        let uri = try OTPAuthURI(setupCode)
        try add(issuer: uri.issuer, name: uri.account, totp: uri.totp)
    }

    func add(_ export: GoogleAuthenticatorExport) throws {
        for account in export.accounts {
            try add(issuer: account.issuer, name: account.name, totp: account.totp)
        }
    }

    func delete(_ account: Account) {
        do {
            try keychain.delete(key: account.id.uuidString)
            accounts.removeAll { $0.id == account.id }
        } catch {
            errorMessage = "Could not delete the account: \(error.localizedDescription)"
        }
    }
}
