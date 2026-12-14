# Changelog

All notable changes to **GTV Remote** are documented in this file.

## [1.1.2] - 2026-12-14

### Bug Fixes
- **Standalone Settings Window**: Opened General Settings in an independent macOS window instead of a modal sheet so `Cmd+Q`, `Cmd+W`, and Sparkle update termination work cleanly while Settings is open.
- **Auto-Dismiss Sheets on Update**: Automatically dismisses any open modal sheets (Device List, Pairing, Shortcuts, Quick Apps) before Sparkle installs an update and relaunches the app.

## [1.1.1] - 2026-12-14

### What's New
- **Reset Pairing in Settings**: Added a **Reset Pairing** button with confirmation dialog in Settings → Diagnostics to disconnect, clear saved pairing state, and generate a fresh unique client certificate.

### Bug Fixes
- **Multi-Mac Pairing Collision**: Generated unique per-device client certificate Common Names (`GTVRemoteMac-<id>`) and host-specific pairing client names on new installs and re-pairing so multiple Macs controlling the same TV no longer overwrite each other in Android TV Remote Service's keystore. Existing working pairings remain untouched.
- **Sparkle & System UI Localization**: Declared 7 supported languages via `CFBundleLocalizations` and `*.lproj/InfoPlist.strings` and synced selected language to `AppleLanguages` so Sparkle update dialogs and macOS prompts match the system or selected language.

## [1.1.0] - 2026-12-03

### What's New
- **Debug Logging (Opt-in)**: Added a Diagnostics toggle in Settings that saves connection/pairing events (TV Remote Service version, TV certificate fingerprint, certificate rejections) to `~/Library/Logs/GTVRemote/connection.log` for troubleshooting re-pairing issues. Off by default.
- **Automatic Updates (Sparkle)**: Integrated Sparkle 2 for automatic update checks, downloads, and `appcast.xml` generation in release workflows, with update controls in Settings and the app menu.
- **Language Selector in Settings**: Moved the interface language picker from the top header into the Settings sheet for a cleaner remote layout.
- **App Visibility Options**: Added a Settings sheet to choose between **Menu Bar & Dock**, **Menu Bar Only**, or **Dock Only** display modes.
- **Launch at Login**: Added a toggle to automatically launch GTV Remote at macOS login using `SMAppService`.

### Bug Fixes
- **Duplicate Connection on Launch**: Fixed the app opening two remote sessions at startup (saved-IP auto-reconnect plus Bonjour discovery); Bonjour results are now used only as a fallback when the first attempt fails.

## [1.0.6] - 2026-11-23

### What's New
- **Retina DMG Installer**: Added a custom Retina-resolution (`1x`/`2x`) DMG installer background with a drag-to-`Applications` shortcut for effortless installation.
- **Updated Documentation**: Updated multi-language READMEs and website FAQs to reflect official Apple signing and notarization.

## [1.0.5] - 2026-11-23

### What's New
- **Signed & Notarized Releases**: Official `.app` and `.dmg` builds are now signed with an Apple Developer ID certificate and notarized by Apple, eliminating macOS Gatekeeper warnings.
- **Smart Local Signing**: Updated `Makefile` to automatically sign with a local `Developer ID Application` certificate when present, falling back to ad-hoc signing for contributors.
- **Website & Docs**: Added GitHub Pages promotional site and 7-language README guides.

## [1.0.4] - 2026-10-29

### Bug Fixes
- **Dynamic IP Tracking**: Automatically tracks IP address changes for paired TVs over Bonjour mDNS.
- **Certificate Rejection Handling**: Improved handling and recovery when a TV rejects a client certificate.

## [1.0.3] - 2026-10-16

### Bug Fixes
- **Pairing Secret Calculation**: Stripped leading null bytes from RSA modulus and exponent per the Polo specification to fix pairing failures on affected devices.

## [1.0.2] - 2026-09-29

### Bug Fixes
- **Pairing & Reconnection**: Resolved pairing handshake issues and preserved the auto-reconnect flag across connection state changes.
- **UI Fixes**: Fixed minor interface glitches in the remote window.

## [1.0.1] - 2026-09-15

### Bug Fixes
- **Keyboard Shortcuts**: Restored the keyboard shortcuts event monitor.

## [1.0.0] - 2026-09-15

### Initial Release
- Native macOS menu bar & floating HUD remote for Google TV / Android TV (Google TV Remote Protocol v2).
- Automatic Bonjour mDNS discovery, TLS pairing, D-pad & media controls, Quick Apps deep links, and 7-language localization.
