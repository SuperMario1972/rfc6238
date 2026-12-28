# rfc6238

An iPhone authenticator app for iOS 15 or later. It shows a live list of TOTP codes (RFC 6238),
scans two-factor setup QR codes, and imports accounts from Google Authenticator.

## Build it on GitHub

`.github/workflows/build.yml` runs on every push, or from the Actions tab with "Run workflow".
It runs the RFC tests, builds the app, and attaches `rfc6238_v<version>.ipa` to the finished run under Artifacts.
The workflow only runs when it is in `.github/workflows/` at the top of the repository.

## Install it on an iPhone

The IPA is not signed, and iOS only installs signed apps. A tool such as [Sideloadly](https://sideloadly.io)
(Windows and macOS) signs it with your Apple ID and installs it over a cable. With a free Apple ID the
app stops opening after 7 days until it is signed again; with a paid developer account it lasts a year.

To build and run it from Xcode instead, open `TotpMario.xcodeproj`, pick your team and change the bundle
identifier. For an iPhone with iOS 15 or 16 use Xcode 16 to 26.6, because Xcode 27 only runs apps on
devices with iOS 17 or later.

## Import from Google Authenticator

1. In Google Authenticator, open the menu, then Transfer accounts > Export accounts.
2. In this app, tap + and scan the QR code. A large export has several codes; scan them one after another.

If both apps are on the same phone, take a screenshot of the code and use the photo button.
Delete the screenshot afterwards, also from Recently Deleted, because it contains your secrets.
Keep the accounts in Google Authenticator until you have checked that both apps show the same codes.

## How it follows the standards

| Part | Standard | File |
| --- | --- | --- |
| Time steps, SHA-1/256/512 | RFC 6238, with T0 = 0 | `TOTPKit/Sources/TOTPKit/TOTP.swift` |
| HMAC and truncation | RFC 4226, section 5.3 | `TOTPKit/Sources/TOTPKit/TOTP.swift` |
| Secret keys as text | RFC 4648, section 6 | `TOTPKit/Sources/TOTPKit/Base32.swift` |

`TOTPKit` has no UI code. Its tests cover all vectors in RFC 6238 Appendix B and RFC 4226 Appendix D.
Run them with `swift test` in `TOTPKit/`. The app itself is in `TotpMario/`.

## Internal names

The app was called Totp Mario before. The bundle identifier `com.example.TotpMario` and the Keychain service
`TotpMario.accounts` keep the old name on purpose: with different ones, an update would not find the saved accounts.

## Font

The app uses [VT323](https://fonts.google.com/specimen/VT323) by Peter Hull, under the SIL Open Font License 1.1.
The licence is in `TotpMario/Fonts/VT323-OFL.txt`.

## Behaviour to know about

- Secrets are stored in the Keychain on this device only. They are not backed up to another phone,
  so keep each service's recovery codes.
- Codes depend on the phone's clock being right.
- Counter-based (HOTP) accounts are not supported. An import skips them and lists their names.
