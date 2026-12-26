import SwiftUI
import TOTPKit

struct AccountListView: View {
    @Environment(AccountStore.self) private var store
    @State private var isAdding = false
    @State private var accountToDelete: Account?

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.accounts) { account in
                    AccountRow(account: account)
                        .swipeActions {
                            Button("Delete", systemImage: "trash") { accountToDelete = account }
                                .tint(.red)
                        }
                }
            }
            .overlay {
                if store.accounts.isEmpty {
                    ContentUnavailableView(
                        "No accounts",
                        systemImage: "qrcode.viewfinder",
                        description: Text("Tap + and scan the QR code from a service's two-factor setup page.")
                    )
                }
            }
            .navigationTitle("Codes")
            .toolbar {
                Button("Add account", systemImage: "plus") { isAdding = true }
            }
            .sheet(isPresented: $isAdding) { AddAccountView() }
            .confirmationDialog(
                "Delete \(accountToDelete?.title ?? "account")?",
                isPresented: Binding(
                    get: { accountToDelete != nil },
                    set: { if !$0 { accountToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: accountToDelete
            ) { account in
                Button("Delete", role: .destructive) { store.delete(account) }
            } message: { _ in
                Text("The secret can't be recovered. Turn off two-factor for this service first, or you may be locked out.")
            }
            .alert(
                "Something went wrong",
                isPresented: Binding(
                    get: { store.errorMessage != nil },
                    set: { if !$0 { store.errorMessage = nil } }
                )
            ) {
                Button("OK") {}
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }
}

private struct AccountRow: View {
    let account: Account
    @State private var copyCount = 0
    @State private var showsCopied = false

    /// A start on a whole second, so the code changes exactly when the period ends.
    private let start = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let code = account.totp.code(at: context.date)
            let remaining = account.totp.secondsRemaining(at: context.date)

            Button { copy() } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(account.title).font(.headline)
                        if !account.subtitle.isEmpty {
                            Text(account.subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text(showsCopied ? "Copied" : grouped(code))
                            .font(.system(.largeTitle, design: .monospaced))
                            .foregroundStyle(remaining <= 5 ? Color.red : Color.accentColor)
                    }
                    Spacer()
                    Gauge(value: Double(remaining), in: 0...Double(account.totp.period)) {
                        EmptyView()
                    } currentValueLabel: {
                        Text("\(remaining)")
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(remaining <= 5 ? Color.red : Color.accentColor)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Copies the code")
        }
        .sensoryFeedback(.success, trigger: copyCount)
        .task(id: copyCount) {
            guard copyCount > 0 else { return }
            showsCopied = true
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { showsCopied = false }
        }
    }

    private func copy() {
        // Keep the code off other devices' clipboards, and clear it after a minute.
        UIPasteboard.general.setItems(
            [["public.utf8-plain-text": account.totp.code()]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
        )
        copyCount += 1
    }

    /// "123456" becomes "123 456".
    private func grouped(_ code: String) -> String {
        let middle = code.index(code.startIndex, offsetBy: code.count / 2)
        return "\(code[..<middle]) \(code[middle...])"
    }
}
