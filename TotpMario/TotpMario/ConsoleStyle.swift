import CoreText
import SwiftUI

/// The look of an old text terminal: one bitmap-style font, and only black, white and greys.
enum Console {
    static let foreground = Color.white
    static let dimmed = Color(white: 0.65)
    static let line = Color(white: 0.35)
    static let background = Color.black

    /// Makes the bundled font available. Call it once, before the first view appears.
    static func registerFont() {
        guard let url = Bundle.main.url(forResource: "VT323-Regular", withExtension: "ttf") else {
            assertionFailure("VT323-Regular.ttf is missing from the app")
            return
        }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

extension Font {
    /// The terminal font. It follows the text size chosen in the iOS settings.
    static func console(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("VT323-Regular", size: size, relativeTo: style)
    }
}

/// The bar at the top of a screen: a title, and text buttons on the right.
struct ConsoleHeader<Buttons: View>: View {
    let title: String
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.console(34, relativeTo: .title))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                buttons
            }
            .padding(.horizontal)
            .padding(.vertical, 4)
            Rectangle().fill(Console.line).frame(height: 1)
        }
        .foregroundColor(Console.foreground)
        .background(Console.background)
    }
}

/// A button drawn as text in brackets, such as `[SAVE]`.
struct ConsoleButton: View {
    let text: String
    let accessibilityLabel: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    init(_ text: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.text = text
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text("[\(text)]")
                .font(.console(24))
                .lineLimit(1)
                .foregroundColor(isEnabled ? Console.foreground : Console.line)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
