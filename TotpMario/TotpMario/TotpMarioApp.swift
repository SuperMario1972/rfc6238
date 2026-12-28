import SwiftUI

@main
struct TotpMarioApp: App {
    @StateObject private var store = AccountStore()

    init() {
        Console.registerFont()
    }

    var body: some Scene {
        WindowGroup {
            AccountListView()
                .environmentObject(store)
                .font(.console(22))
                .foregroundColor(Console.foreground)
                .tint(Console.foreground)
                .preferredColorScheme(.light)
        }
    }
}
