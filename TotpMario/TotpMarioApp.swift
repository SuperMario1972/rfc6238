import SwiftUI

@main
struct TotpMarioApp: App {
    @State private var store = AccountStore()

    var body: some Scene {
        WindowGroup {
            AccountListView()
                .environment(store)
        }
    }
}
