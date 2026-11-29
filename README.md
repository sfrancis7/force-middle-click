# Force Middle Click

A small macOS menu-bar app that turns a trackpad **force click** into a **middle mouse button** press.

- **Force click**: middle click
- **Force click and drag**: middle drag, e.g. to pan in Houdini, Blender or Maya
- **Normal clicks and drags**: unchanged

No stray left click reaches the app before the middle click, so a force click won't clear a selection or start a box select. The app collects nothing and writes no logs: no files, no system log, no network access.

Requires macOS 13 or later and a Force Touch trackpad.

## Install

Build from source. Only the Xcode Command Line Tools are needed (`xcode-select --install`):

```bash
git clone https://github.com/sfrancis7/force-middle-click.git
cd force-middle-click
make install
```

This builds the app, copies it to `/Applications` and launches it. On first launch macOS asks for **Accessibility** permission (System Settings › Privacy & Security › Accessibility). The app needs it to see and rewrite clicks. It starts working within a couple of seconds of you granting it, with no restart needed.

The menu-bar icon has **Enabled**, **Launch at Login** and **Quit**.

## How it works

Every left press is held back for up to 250 ms:

| What you do | What the app sees |
| --- | --- |
| Release quickly | A normal click, replayed as soon as you release |
| Move more than 4 pt | A normal drag, replayed with the original press |
| Keep holding without much pressure | A normal press, let through after 250 ms |
| Press to the force-click stage | Middle down, then middle drag and middle up |

While a press is getting firmer, the hold extends up to 1.2 s so a slow force click is still caught. If you force-click after a left press has already been let through, the app ends the left press first and then switches to middle.

A CGEventTap doesn't receive `NSEvent` pressure events. Force data instead arrives in gesture events with an undocumented HID subtype and fields. These are decoded in `Sources/ForceMiddleClick/ForceEvent.swift`, the one place to check if a macOS update breaks detection.

## Tuning

Advanced settings, read at launch:

```bash
defaults write io.github.sfrancis7.ForceMiddleClick holdDelay -float 0.25     # seconds a press is held back
defaults write io.github.sfrancis7.ForceMiddleClick maxHold -float 1.2        # max hold while pressing harder
defaults write io.github.sfrancis7.ForceMiddleClick moveSlop -float 4         # points of movement before a drag
defaults write io.github.sfrancis7.ForceMiddleClick firmPressure -float 0.25  # stage-1 pressure that extends the hold
```

Restart the app after changing them. `defaults delete io.github.sfrancis7.ForceMiddleClick <key>` restores the default.

## Development

```bash
make test      # unit tests for the click state machine
make app       # build/ForceMiddleClick.app
make run       # build and launch from build/
make icon      # regenerate Resources/AppIcon.icns
make clean
```

Layout:

- `Sources/ForceMiddleClickCore/ClickStateMachine.swift`: all click logic, with no system calls, unit-tested
- `Sources/ForceMiddleClick/EventTap.swift`: the event tap, which feeds the state machine and carries out its decisions
- `Sources/ForceMiddleClick/ForceEvent.swift`: force-event decoding
- `Sources/ForceMiddleClick/AppDelegate.swift`: menu bar, permission handling, wake recovery
- `Sources/ForceMiddleClick/Settings.swift`: persisted settings

Builds work with the Command Line Tools alone; full Xcode isn't needed.

### Signing

macOS ties Accessibility permission to the app's code signature. With ad-hoc signing every build has a new signature, and the permission has to be granted again. The Makefile signs with a code-signing identity named **"ForceMiddleClick Local"** if one is in your keychain, so local rebuilds keep their permission. To create one, open Keychain Access › Certificate Assistant › Create a Certificate…, name it `ForceMiddleClick Local`, and set the type to **Code Signing**. If permission ever gets stuck after a signature change, reset it and grant it again:

```bash
tccutil reset Accessibility io.github.sfrancis7.ForceMiddleClick
```

## Uninstall

```bash
pkill -x ForceMiddleClick
rm -rf /Applications/ForceMiddleClick.app
tccutil reset Accessibility io.github.sfrancis7.ForceMiddleClick   # remove its Accessibility entry
defaults delete io.github.sfrancis7.ForceMiddleClick                # remove saved settings
```

If Launch at Login was on, turn it off from the menu before deleting the app, or remove it later in System Settings › General › Login Items. If you created the "ForceMiddleClick Local" signing certificate, delete it in Keychain Access.

## Releasing

Release builds for other Macs need an Apple Developer ID and notarization:

```bash
xcrun notarytool store-credentials forcemiddleclick   # once
make release SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
make notarize SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
```

Then publish `build/ForceMiddleClick-<version>.zip`. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` for each release.

## License

MIT. See [LICENSE](LICENSE).
