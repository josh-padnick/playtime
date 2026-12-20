<img src="Artwork/Playtime.png" width="112" height="112" alt="Playtime stopwatch">

# Playtime

Ever hit Play on your Mac to resume a song and get a video from a browser tab you forgot was open?

Playtime is a little macOS menu bar app that lets you choose which player gets **Play/Pause**, **Previous**, and **Next**. It leaves volume, mute, and regular keyboard input alone.

## Check Brave first

If Brave is installed and priority routing is off, Playtime offers a check once at setup. To repeat it, click the stopwatch, open **Settings…** (⌘,), and click **Check…** beside **Brave Browser**. No system-wide permission is needed.

1. Play a video in Brave with your music player open. Click **Test Play/Pause**, then press the physical Play/Pause key once within 10 seconds.
2. If Brave responds and you want to keep the keys for music, click **Copy Address & Open Brave**. Paste `brave://flags/#hardware-media-key-handling` in the address bar and press Return.
3. Set **Hardware Media Key Handling** to **Disabled** and relaunch Brave. Repeat the test. Choose **Default** and relaunch to undo.

The test checks whether Brave starts or stops audio output. It can't read the flag or tell what caused a change. Several tabs playing at once can mask a change. If the flag is unavailable in your version, skip this step.

Disabling the flag affects every Brave tab, including when you want the browser to handle the keys. macOS still chooses among the other players. Leave the flag at **Default** if you want Brave as a fallback with priority routing.

## Optional priority routing

To choose a player explicitly, open **Settings…** from the stopwatch and click **Enable…** beside **Priority routing**. This requires broad system access. Once enabled, **Automatic** tries these in order on each press.

1. [cliamp](https://github.com/bjarneo/cliamp) gets the key when its local control socket is available.
2. Spotify gets the key if the desktop app is open.
3. macOS handles the original key through Now Playing.

Paused players count, so you can resume a song. To override the order, use the stopwatch menu or **Settings → Preferred player** to choose **cliamp**, **Spotify**, or **Browser / macOS**. Playtime remembers your choice. If a selected app is closed, the key passes through to macOS.

Browser mode hands control back to the system. Start playback in the tab you want first. macOS can select another media app if it was the last one playing.

## Install from source

You'll need macOS 14.4 or later and the Xcode Command Line Tools. Run `xcode-select --install` if you need the tools.

```sh
git clone https://github.com/josh-padnick/playtime.git
cd playtime
make check
open build
```

Drag **Playtime.app** into Applications and open it. The stopwatch menu shows who handles your keys. You can keep using the Brave check with macOS handling playback.

If you want priority routing, review the warning after clicking **Enable…** before opening System Settings. Playtime reveals the running copy in Finder. Under **Privacy & Security**, add that copy to **System & App Protection Override** (called **Accessibility** on older macOS releases). If an upgrade breaks routing, remove the old entry and add the new copy. You can revoke this permission at any time.

- Turn on **Settings → Start at login** to launch Playtime automatically. If a login agent already starts Playtime, it can pass `--managed-login` to avoid a second login item.
- Allow Playtime to control Spotify when macOS asks. You can review that permission under **Privacy & Security → Automation**.
- For cliamp, use a version with the v2 control protocol and the default socket at `~/.config/cliamp/cliamp.sock`. Tested with cliamp 2.4.0.

Local builds are ad hoc signed. To uninstall, turn off **Start at login**, quit Playtime, revoke any permissions you granted, and move the app to the Trash.

## Development

`make` builds the app, including its icon, with Apple system tools. `make check` also runs the Settings window, Brave setup, and media key tests and Clang static analysis. Tests use a disposable local socket and synthetic events. They don't post any keys to your desktop.

See [SECURITY.md](SECURITY.md) for the permission model and review checklist. Playtime is released under the [MIT license](LICENSE).
