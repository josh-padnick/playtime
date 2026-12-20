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

Drag **Playtime.app** into Applications and open it. Then enable **Playtime** in **System Settings → Privacy & Security → Accessibility**. The exclamation mark in the stopwatch changes to a play button when the keys are ready.

- Choose **Start at Login** to launch Playtime automatically. If a login agent already starts Playtime, it can pass `--managed-login` to avoid a second login item.
- Allow Playtime to control Spotify when macOS asks. You can review that permission under **Privacy & Security → Automation**.
- For cliamp, use a version with the v2 control protocol and the default socket at `~/.config/cliamp/cliamp.sock`. Tested with cliamp 2.4.0.

Local builds are ad hoc signed. After rebuilding, you may need to remove the previous entry in Accessibility and add the new app. To uninstall, turn off Start at Login, quit Playtime, remove its Accessibility permission, and move the app to the Trash.

## Development

`make` builds the app, including its icon, with Apple system tools. `make check` also runs the media key tests and Clang static analysis. Tests use a disposable local socket and synthetic events. They don't post any keys to your desktop.

See [SECURITY.md](SECURITY.md) for the permission model and review checklist. Playtime is released under the [MIT license](LICENSE).
