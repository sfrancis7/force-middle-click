# Security

## What the app can access

Force Middle Click needs **Accessibility** permission, which lets it see and change mouse input system-wide. It uses that permission narrowly:

- It watches only left-button events, and trackpad gesture events while a press is in progress. It never sees the keyboard.
- It has no network access, collects nothing, and writes no logs or files. The only data it keeps is its own settings in `UserDefaults`.
- It exposes nothing to other apps: no URL scheme, XPC service, AppleScript dictionary or open ports.
- It has no third-party dependencies.

## Hardening

- Built with the hardened runtime and no entitlements, so library injection (`DYLD_INSERT_LIBRARIES`) and loading unsigned code are blocked.
- macOS grants Accessibility to the app's code signature, not its name. A modified bundle fails the check and loses the permission.
- Settings read from `UserDefaults` are clamped to safe ranges.

## Your signing key

If you sign local builds with a self-signed certificate, keep its private key in your login keychain and nowhere else. Anyone holding that key can sign code that macOS treats as this app, and that code would inherit its Accessibility permission. Delete the certificate when you stop using the app.

## Reporting a vulnerability

Please report security issues privately through [GitHub's private vulnerability reporting](https://github.com/sfrancis7/force-middle-click/security/advisories/new) rather than in a public issue.
