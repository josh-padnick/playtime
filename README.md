<img src="Artwork/Playtime.png" width="112" height="112" alt="Playtime stopwatch">

# Playtime

Ever hit Play on your Mac to resume a song and get a video from a browser tab you forgot was open?

Playtime is a little macOS menu bar app that lets you choose which player gets **Play/Pause**, **Previous**, and **Next**. It leaves volume, mute, and regular keyboard input alone.

## Choose a player

Click the stopwatch and select **Automatic**, **cliamp**, **Spotify**, or **macOS Now Playing**. The checkmark shows your saved preference. Choosing a player never requests permission. Until you grant system-wide control, macOS still decides which app receives the keys.

## Stop browser tabs from taking over

Open **Settings… → Default Browser → Details**. Playtime detects the default HTTPS browser, which may differ from the app currently playing audio. Changing the browser setting requires no extra permissions.

- For supported Chromium browsers such as Brave, Chrome, and Edge, Playtime checks the running browser’s media key override while Settings is open. Click **Copy Address & Open Browser**, paste into the address bar, and press Return. Set **Hardware Media Key Handling** to **Disabled** if available, then relaunch. Choose **Default** and relaunch to undo. A missing override does not prove how the browser behaves.
- For Firefox, search its settings for **Control media**. For Safari, close the media tab and resume playback in your music app. Playtime shows instructions when it can’t read a live value.

Disabling browser handling removes all its tabs from media key control. macOS still chooses among the other apps.

## Optional system-wide control

To enforce the saved choice, go to **Settings → Advanced → System-wide player control → Review…**. The required permission can let Playtime control other apps and access all your data. You can skip it if the browser change solves the problem.

With access enabled, **Automatic** tries these in order on each press.

1. [cliamp](https://github.com/bjarneo/cliamp) gets the key when its local control socket is available.
2. Spotify gets the key if the desktop app is open.
3. macOS handles the original key through Now Playing.

Paused players count, so you can resume a song. If a selected player is closed, the key passes through to macOS. **macOS Now Playing** always passes keys through and needs no permission.

## Install from source

You'll need macOS 14.4 or later and the Xcode Command Line Tools. Run `xcode-select --install` if you need the tools.

```sh
git clone https://github.com/josh-padnick/playtime.git
cd playtime
make check
open build
```

Drag **Playtime.app** into Applications and open it. Click the stopwatch to choose a player or open Settings.

For optional system-wide control, read the warning under **Advanced** before opening System Settings. Playtime reveals the running copy in Finder. Under **Privacy & Security**, add that copy to **System & App Protection Override** (called **Accessibility** on older macOS releases). If an upgrade breaks routing, remove the old entry and add the new copy. You can revoke this permission at any time.

- Turn on **Settings → Start at login** to launch Playtime automatically. If a login agent already starts Playtime, it can pass `--managed-login` to avoid a second login item.
- Allow Playtime to control Spotify when macOS asks. You can review that permission under **Privacy & Security → Automation**.
- For cliamp, use a version with the v2 control protocol and the default socket at `~/.config/cliamp/cliamp.sock`. Tested with cliamp 2.4.0.

Local builds are ad hoc signed. To uninstall, turn off **Start at login**, quit Playtime, revoke any permissions you granted, and move the app to the Trash.

## Development

`make` builds the app, including its icon, with Apple system tools. `make check` also runs the Settings window, browser detection, and media key tests and Clang static analysis. Tests use a disposable local socket and synthetic events. They don't post any keys to your desktop.

See [SECURITY.md](SECURITY.md) for the permission model and review checklist. Playtime is released under the [MIT license](LICENSE).
