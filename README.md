<img src="Artwork/Playtime.png" width="112" height="112" alt="Playtime stopwatch">

# Playtime

Ever hit Play on your Mac to resume a song and get a video from a browser tab you forgot was open?

Playtime is a little macOS menu bar app that lets you choose which player gets **Play/Pause**, **Previous**, and **Next**. It leaves volume, mute, and regular keyboard input alone.

## How it works

Click the stopwatch in the menu bar to choose a player. **Automatic** tries these in order on each press.

1. [cliamp](https://github.com/bjarneo/cliamp) gets the key when its local control socket is available.
2. Spotify gets the key if the desktop app is open.
3. macOS handles the original key through Now Playing.

Paused players count, so you can resume a song. To override the order, choose **cliamp**, **Spotify**, or **Browser / macOS**. Playtime remembers your choice. If a selected app is closed, the key passes through to macOS.

Browser mode hands control back to the system. Start playback in the tab you want first. macOS can select another media app if it was the last one playing.

## Install from source

You'll need macOS 14.4 or later and the Xcode Command Line Tools. Run `xcode-select --install` if you need the tools.

```sh
git clone https://github.com/josh-padnick/playtime.git
cd playtime
make check
open build
```

Drag **Playtime.app** into Applications and open it. If the stopwatch shows an exclamation mark, macOS still handles the keys.

1. Click the stopwatch and choose **Enable Media Keys**. Playtime reveals the running app in Finder and opens **System Settings → Privacy & Security**.
2. Open **System & App Protection Override** on macOS 27.3 or later, or **Accessibility** on older versions. Click **+** and add the selected copy of **Playtime.app** if it isn't listed. Review the permission before granting it. Filtering media keys is system-wide.
3. Wait for the play button to appear inside the stopwatch. You can now choose a player. If the exclamation mark remains after an upgrade, remove the old Playtime entry and add the copy revealed by **Enable Media Keys**.

- Choose **Start at Login** to launch Playtime automatically. If a login agent already starts Playtime, it can pass `--managed-login` to avoid a second login item.
- Allow Playtime to control Spotify when macOS asks. You can review that permission under **Privacy & Security → Automation**.
- For cliamp, use a version with the v2 control protocol and the default socket at `~/.config/cliamp/cliamp.sock`. Tested with cliamp 2.4.0.

Local builds are ad hoc signed. To uninstall, turn off Start at Login, quit Playtime, remove its Accessibility permission, and move the app to the Trash.

## Development

`make` builds the app, including its icon, with Apple system tools. `make check` also runs the media key tests and Clang static analysis. Tests use a disposable local socket and synthetic events. They don't post any keys to your desktop.

See [SECURITY.md](SECURITY.md) for the permission model and review checklist. Playtime is released under the [MIT license](LICENSE).
