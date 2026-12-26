# Totp Mario

An iPhone authenticator app. It scans `otpauth://` QR codes and shows TOTP codes (RFC 6238).

## Run it

1. Open `TotpMario.xcodeproj` in Xcode 16 or later.
2. In the target's Signing & Capabilities tab, pick your team and change the bundle identifier
   from `com.example.TotpMario` to your own.
3. Run on an iPhone with iOS 17 or later. The simulator has no camera, but it can read a QR code from a photo.

## Layout

- `TOTPKit/`: HOTP, TOTP, Base32 and `otpauth://` parsing, with no UI code. Run its tests with `swift test`.
- `TotpMario/`: the SwiftUI app, camera scanner and Keychain storage.

## Use the library alone

```swift
let uri = try OTPAuthURI(textFromQRCode)
uri.totp.code()              // "492039"
uri.totp.secondsRemaining()  // 17
```

## Behaviour to know about

- Secrets are stored in the Keychain on this device only. They are not backed up to another phone,
  so keep each service's recovery codes.
- Codes depend on the phone's clock being right.
- Not supported: counter-based (HOTP) accounts and Google Authenticator export codes.
