import SwiftUI
import TOTPKit

struct AccountListView: View {
    @EnvironmentObject private var store: AccountStore
    @State private var isAdding = false
    @State private var accountToDelete: Account?

    var body: some View {
        NavigationView {
            List {
                ForEach(store.accounts) { account in
                    AccountRow(account: account)
                        .swipeActions {
                            Button { accountToDelete = account } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                }
            }
            .overlay {
                if store.accounts.isEmpty {
                    PlaceholderView(
                        "No accounts",
                        systemImage: "qrcode.viewfinder",
                        message: "Tap + and scan a two-factor setup QR code, or an export from Google Authenticator."
                    )
                }
            }
            .navigationTitle("Codes")
            .toolbar {
                Button { isAdding = true } label: {
                    Label("Add account", systemImage: "plus")
                }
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
        .navigationViewStyle(.stack)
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
                    CountdownRing(remaining: remaining, period: account.totp.period)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Copies the code")
        }
        .task(id: copyCount) {
            guard copyCount > 0 else { return }
            showsCopied = true
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled { showsCopied = false }
        }
    }

    private func copy() {
        // Keep the code off other devices' clipboards, and clear it after a minute.
        UIPasteboard.general.setItems(
            [["public.utf8-plain-text": account.totp.code()]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copyCount += 1
    }

    /// "123456" becomes "123 456".
    private func grouped(_ code: String) -> String {
        let middle = code.index(code.startIndex, offsetBy: code.count / 2)
        return "\(code[..<middle]) \(code[middle...])"
    }
}

private struct CountdownRing: View {
    let remaining: Int
    let period: Int

    var body: some View {
        let color = remaining <= 5 ? Color.red : Color.accentColor

        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(remaining) / CGFloat(period))
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(remaining)").font(.footnote.monospacedDigit())
        }
        .frame(width: 40, height: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(remaining) seconds left")
    }
}
