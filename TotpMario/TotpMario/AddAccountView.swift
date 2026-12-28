import CoreImage
import SwiftUI
import TOTPKit

struct AddAccountView: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var isEnteringManually = false
    @State private var isPickingPhoto = false
    @State private var photo: NSItemProvider?
    /// For each Google Authenticator export, the positions of the QR codes imported so far.
    @State private var importedParts: [Int: Set<Int>] = [:]
    @State private var skippedNames: [String] = []
    @State private var isShowingSkipped = false

    var body: some View {
        VStack(spacing: 0) {
            ConsoleHeader(title: "Add account") {
                if isEnteringManually {
                    ConsoleButton("QR", accessibilityLabel: "Scan QR code") { isEnteringManually = false }
                } else {
                    ConsoleButton("PHOTO", accessibilityLabel: "Read from photo") { isPickingPhoto = true }
                    ConsoleButton("KEY", accessibilityLabel: "Enter manually") { isEnteringManually = true }
                }
                ConsoleButton("X", accessibilityLabel: "Cancel") { dismiss() }
            }
            if isEnteringManually {
                ManualEntryView(onSave: { dismiss() })
            } else {
                scanner
            }
        }
        .background(Console.background.ignoresSafeArea())
        // A sheet doesn't take these over from the screen below it on every iOS version.
        .font(.console(22))
        .foregroundColor(Console.foreground)
        .tint(Console.foreground)
        .preferredColorScheme(.light)
        // Read the photo only after the picker has closed, because a valid code closes this sheet too.
        .sheet(isPresented: $isPickingPhoto, onDismiss: readPhoto) {
            PhotoPicker { provider in
                photo = provider
                isPickingPhoto = false
            }
            .ignoresSafeArea()
        }
        .alert("Some accounts were not imported", isPresented: $isShowingSkipped) {
            Button("OK") { dismiss() }
        } message: {
            Text("They are not time-based or use unsupported settings: \(skippedNames.joined(separator: ", ")).")
        }
    }

    private var scanner: some View {
        QRScannerView(onCode: add)
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .bottom) {
                Text(message ?? "Point the camera at a setup QR code or a Google Authenticator export.")
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Console.background)
                    .overlay(Rectangle().stroke(Console.foreground, lineWidth: 1))
                    .padding()
            }
    }

    private func add(_ code: String) {
        do {
            if GoogleAuthenticatorExport.isExport(code) {
                try importPart(GoogleAuthenticatorExport(code))
            } else {
                try store.add(setupCode: code)
                dismiss()
            }
        } catch {
            message = error.localizedDescription
        }
    }

    /// Saves the accounts of one export QR code, and closes the screen once all codes of the export are in.
    private func importPart(_ export: GoogleAuthenticatorExport) throws {
        try store.add(export)

        let isNew = importedParts[export.batchID, default: []].insert(export.batchIndex).inserted
        if isNew { skippedNames += export.skippedNames }

        let importedCount = importedParts[export.batchID, default: []].count
        if importedCount < export.batchCount {
            message = "Imported QR code \(importedCount) of \(export.batchCount). Now scan the next one."
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if skippedNames.isEmpty {
            dismiss()
        } else {
            isShowingSkipped = true
        }
    }

    private func readPhoto() {
        guard let provider = photo else { return }
        photo = nil

        Task {
            guard let data = await PhotoPicker.imageData(from: provider),
                  let image = CIImage(data: data) else {
                message = "Could not open that photo."
                return
            }
            let detector = CIDetector(
                ofType: CIDetectorTypeQRCode,
                context: nil,
                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
            )
            let codes = (detector?.features(in: image) ?? [])
                .compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            guard let code = codes.first(where: { $0.lowercased().hasPrefix("otpauth") }) ?? codes.first else {
                message = "No QR code found in that photo."
                return
            }
            add(code)
        }
    }
}

private struct ManualEntryView: View {
    let onSave: () -> Void

    @EnvironmentObject private var store: AccountStore
    @State private var issuer = ""
    @State private var name = ""
    @State private var secret = ""
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                field("Service", text: $issuer)
                field("Account", text: $name)
                    .textInputAutocapitalization(.never)
                field("Secret key", text: $secret)
                    .textInputAutocapitalization(.characters)
                Text(message ?? "Uses the usual settings: SHA-1, 6 digits, 30 seconds.")
                    .font(.console(20, relativeTo: .footnote))
                    .foregroundColor(Console.dimmed)
                ConsoleButton("SAVE", accessibilityLabel: "Save", action: save)
                    .disabled(secret.isEmpty || (issuer.isEmpty && name.isEmpty))
            }
            .padding()
        }
        .autocorrectionDisabled()
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(label):")
                .foregroundColor(Console.dimmed)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                Text(">").accessibilityHidden(true)
                TextField("", text: text)
                    .font(.console(26))
                    .accessibilityLabel(label)
            }
            .frame(minHeight: 44)
            Rectangle().fill(Console.line).frame(height: 1)
        }
    }

    private func save() {
        guard let data = Base32.decode(secret), let totp = TOTP(secret: data) else {
            message = "The secret is not valid Base32."
            return
        }
        do {
            try store.add(issuer: issuer, name: name, totp: totp)
            onSave()
        } catch {
            message = error.localizedDescription
        }
    }
}
