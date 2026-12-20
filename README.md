<img src="Artwork/Playtime.png" width="112" height="112" alt="Playtime stopwatch">

# Playtime

Ever hit Play on your Mac to resume a song and get a video from a browser tab you forgot was open?

Playtime is a little macOS menu bar app that lets you choose which player gets **Play/Pause**, **Previous**, and **Next**. It leaves volume, mute, and regular keyboard input alone.

## Turn Playtime on or off

Click the stopwatch in the menu bar and choose **Turn Playtime Off** or **Turn Playtime On**. When off, Playtime stops intercepting keys and checking the browser. The stopwatch shows a pause symbol. Your player choice, browser settings, and macOS permissions stay as they were. Playtime remembers the on/off setting across restarts.

When Playtime is on, **Settings…** marks the active mode. The checkmark beside a player in the menu shows the preference saved for Permissive Mode. Choosing a player never requests permission.

## Limited Permissions Mode

We recommend starting here because this mode needs no extra access. macOS chooses which app gets the keys. To keep browser tabs from taking over, disable media key handling in the browser. Playtime shows your default HTTPS browser under **Settings… → Limited Permissions Mode**. Other browsers have their own settings.

A green check means browser media key handling is disabled. A red X means it’s enabled. Click **How to Fix** for instructions. A gray globe means Playtime can’t confirm the setting. Click **Details** to check manually.

- For supported Chromium browsers such as Brave, Chrome, and Edge, Playtime checks the running browser’s media key override while Settings is open. Click **Copy Address & Open Browser**, paste into the address bar, and press Return. Set **Hardware Media Key Handling** to **Disabled** if available, then relaunch. Choose **Default** and relaunch to undo. A missing override does not prove how the browser behaves.
- For Firefox, search its settings for **Control media**. For Safari, close the media tab and resume playback in your music app. Playtime shows instructions when it can’t read a live value.

Disabling browser handling removes all its tabs from media key control. macOS still chooses among the other apps.

## Permissive Mode

Permissive Mode sends playback keys directly to your preferred player when it’s available, regardless of other apps’ media key settings. Skip this if adjusting the browser solves the problem. The required permission can let Playtime control other apps and read, change, or delete all your data.

To switch, open **Settings → Permissive Mode → Review Access…** and grant the permission in System Settings. To return to Limited Permissions Mode, choose **Manage Access…** and revoke it.

Select **Use Default Priorities** from the stopwatch menu or the **Preferred player** list in Settings. Playtime tries the first available player on each press. The order is fixed and shown below the list.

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

For direct key control, read the warning under **Permissive Mode** before opening System Settings. Playtime reveals the running copy in Finder. Under **Privacy & Security**, add that copy to **System & App Protection Override** (called **Accessibility** on older macOS releases). If an upgrade breaks routing, remove the old entry and add the new copy. You can revoke this permission at any time.

- Turn on **Settings → Start at login** to launch Playtime automatically. If a login agent already starts Playtime, it can pass `--managed-login` to avoid a second login item.
- Allow Playtime to control Spotify when macOS asks. You can review that permission under **Privacy & Security → Automation**.
- For cliamp, use a version with the v2 control protocol and the default socket at `~/.config/cliamp/cliamp.sock`. Tested with cliamp 2.4.0.

Local builds are ad hoc signed. To uninstall, turn off **Start at login**, quit Playtime, revoke any permissions you granted, and move the app to the Trash.

## Development

`make` builds the app, including its icon, with Apple system tools. `make check` also runs the Settings window, browser detection, and media key tests and Clang static analysis. Tests use a disposable local socket and synthetic events. They don't post any keys to your desktop.

See [SECURITY.md](SECURITY.md) for the permission model and review checklist. Playtime is released under the [MIT license](LICENSE).
