# Security and privacy

Playtime runs as the signed-in user. It has no network listener, updater, analytics, or third-party runtime dependencies.

## What the app can access

- While Settings is open in Limited Permissions Mode, Playtime asks macOS for the default HTTPS browser. For supported Chromium browsers it checks child helper processes inside that browser’s bundle for the hardware media key feature switch. It reads argument records into temporary memory, parses only the argument list, and discards the buffer. It never logs command lines, opens browser profiles, records audio, reads tabs, or changes settings. **Copy Address & Open Browser** replaces the clipboard with a fixed settings address and opens the detected browser only when clicked.
- Optional **Permissive Mode** intercepts and consumes media key events. The macOS permission for this (System & App Protection Override or Accessibility) can grant broad control over apps and data beyond what Playtime uses. Review the code before granting it. Playtime subscribes only to system-defined events and handles the playback buttons. It does not request typed text, read browser tabs, or log key presses.
- cliamp commands use the default local Unix socket. Playtime rejects symlinks, non-sockets, files owned by another user, and sockets with group or other permissions. It also checks the connected peer's user ID. It sends only a fixed playback operation and never parses a socket response. A process already running as the same user could impersonate this socket and receive playback commands.
- Spotify commands use Apple events addressed to an existing process. Playtime checks the process against Spotify's bundle ID and Apple-issued signing team before sending a command. macOS controls Automation permission separately.
- The app stores the chosen player and its on/off state in user defaults. Turning Playtime off stops key interception and browser checks. Revoke macOS access separately in System Settings. Login registration uses macOS Service Management unless a login agent manages startup.

## Reviewing a build

Run `make check`. Check the app signature and entitlements with these commands.

```sh
codesign --verify --strict --verbose build/Playtime.app
codesign --display --verbose=2 --entitlements - build/Playtime.app
```

The default build enables hardened runtime and requests only the Apple events entitlement. Ad hoc signing verifies local integrity without authenticating a publisher. Build from a revision you trust and keep the app in a directory other users cannot modify.

## Reporting a problem

Please use the repository's [private vulnerability reporting form](https://github.com/josh-padnick/playtime/security/advisories/new) for sensitive reports. Include the macOS version, Playtime revision, and affected feature. Omit tokens and personal data.
