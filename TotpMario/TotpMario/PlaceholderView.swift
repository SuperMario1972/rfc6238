import SwiftUI

/// A title and a short explanation, shown where there is no other content.
struct PlaceholderView: View {
    let title: String
    let message: String

    init(_ title: String, message: String) {
        self.title = title
        self.message = message
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(title).font(.console(32, relativeTo: .title2))
            Text(message)
                .font(.console(22, relativeTo: .subheadline))
                .foregroundColor(Console.dimmed)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
