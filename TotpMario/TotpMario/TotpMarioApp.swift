import SwiftUI

@main
struct TotpMarioApp: App {
    @StateObject private var store = AccountStore()

    var body: some Scene {
        WindowGroup {
            AccountListView()
                .environmentObject(store)
        }
    }
}
