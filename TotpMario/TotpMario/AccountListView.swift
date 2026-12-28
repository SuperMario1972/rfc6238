import SwiftUI
import TOTPKit

struct AccountListView: View {
    @EnvironmentObject private var store: AccountStore
    @State private var isAdding = false
    @State private var accountToDelete: Account?

    var body: some View {
        VStack(spacing: 0) {
            ConsoleHeader(title: "rfc6238") {
                ConsoleButton("+", accessibilityLabel: "Add account") { isAdding = true }
            }
            List {
                ForEach(store.accounts) { account in
                    AccountRow(account: account)
                        .listRowBackground(Console.background)
                        .listRowSeparatorTint(Console.line)
                        .swipeActions {
                            Button { accountToDelete = account } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(Console.dimmed)
                        }
                }
            }
            .listStyle(.plain)
            .overlay {
                if store.accounts.isEmpty {
                    PlaceholderView(
                        "No accounts",
                        message: "Tap [+] and scan a two-factor setup QR code, or an export from Google Authenticator."
                    )
                }
            }
        }
        .background(Console.background.ignoresSafeArea())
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
            // Without the destructive role, because iOS draws that in red.
            Button("Delete") { store.delete(account) }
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.title).font(.console(26, relativeTo: .headline))
                    if !account.subtitle.isEmpty {
                        Text(account.subtitle)
                            .font(.console(20, relativeTo: .subheadline))
                            .foregroundColor(Console.dimmed)
                    }
                    // Inverse video warns that the code is about to change.
                    Text(showsCopied ? "COPIED" : grouped(code))
                        .font(.console(60, relativeTo: .largeTitle))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 6)
                        .foregroundColor(remaining <= 5 ? Console.background : Console.foreground)
                        .background(remaining <= 5 ? Console.foreground : Console.background)
                        .padding(.horizontal, -6)
                    CountdownBar(remaining: remaining, period: account.totp.period)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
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

/// The time left as text, such as `[##########..........] 15s`.
private struct CountdownBar: View {
    let remaining: Int
    let period: Int

    private let width = 20

    var body: some View {
        // Rounded up, so the bar is only empty when no time is left.
        let filled = min(width, (remaining * width + period - 1) / period)
        let bar = String(repeating: "#", count: filled) + String(repeating: ".", count: width - filled)

        Text("[\(bar)] \(remaining)s")
            .font(.console(22, relativeTo: .footnote))
            .foregroundColor(Console.dimmed)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityLabel("\(remaining) seconds left")
    }
}
