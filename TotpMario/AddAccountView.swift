import CoreImage
import PhotosUI
import SwiftUI
import TOTPKit

struct AddAccountView: View {
    @Environment(AccountStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var photo: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            QRScannerView(onCode: add)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .bottom) {
                    Text(message ?? "Point the camera at the setup QR code.")
                        .multilineTextAlignment(.center)
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding()
                }
                .navigationTitle("Add account")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label("Read from photo", systemImage: "photo")
                        }
                        NavigationLink {
                            ManualEntryView(onSave: { dismiss() })
                        } label: {
                            Label("Enter manually", systemImage: "keyboard")
                        }
                    }
                }
                .task(id: photo) { await readPhoto() }
        }
    }

    private func add(_ code: String) {
        do {
            try store.add(setupCode: code)
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }

    private func readPhoto() async {
        guard let photo else { return }
        defer { self.photo = nil }

        guard let data = try? await photo.loadTransferable(type: Data.self),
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

private struct ManualEntryView: View {
    let onSave: () -> Void

    @Environment(AccountStore.self) private var store
    @State private var issuer = ""
    @State private var name = ""
    @State private var secret = ""
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                TextField("Service", text: $issuer)
                TextField("Account", text: $name)
                    .textInputAutocapitalization(.never)
            }
            Section {
                TextField("Secret key", text: $secret)
                    .textInputAutocapitalization(.characters)
                    .font(.body.monospaced())
            } footer: {
                Text(message ?? "Uses the usual settings: SHA-1, 6 digits, 30 seconds.")
            }
        }
        .autocorrectionDisabled()
        .navigationTitle("Enter manually")
        .toolbar {
            Button("Save", action: save)
                .disabled(secret.isEmpty || (issuer.isEmpty && name.isEmpty))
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
