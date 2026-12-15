<p align="center">
  <img src="Resources/icon.png" width="160" alt="QuitLock icon">
</p>

<h1 align="center">QuitLock</h1>

<p align="center">A tiny macOS menu bar app that stops <b>⌘Q</b> from quitting your apps by accident.</p>

---

## Features

- **Lives in the menu bar only.** No Dock icon, no windows.
- **One-click toggle.** Tick *Disable Cmd+Q* and ⌘Q stops working system-wide. Untick it and ⌘Q works again.
- **Auto-disable in Game Mode.** Optionally blocks ⌘Q only while a game is running fullscreen, then restores your setting when you leave the game.
- **Launch at Login** option.
- Status icon shows the current state: 🔒 blocked, 🎮 blocked by Game Mode, ⌘ allowed, ⚠️ permission missing.

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools (`xcode-select --install`)

## Install with Homebrew

```bash
brew install --cask doblosagonfarix/tap/quitlock
```

## Download

Grab `QuitLock.zip` from the [latest release](https://github.com/doblosagonfarix/QuitLock/releases/latest), unzip it and move `QuitLock.app` to `/Applications`.

The app is not notarized, so macOS may block the first launch. Right-click the app and choose **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/QuitLock.app
```

## Build from source

```bash
git clone https://github.com/doblosagonfarix/QuitLock.git
cd QuitLock
./build.sh --install
```

On first launch macOS asks for **Accessibility** permission (System Settings → Privacy & Security → Accessibility). QuitLock needs it to see and block the ⌘Q key press. Until it is granted, the menu bar icon shows a warning sign.

To build without installing, run `./build.sh`; the app ends up in `build/QuitLock.app`.

## How it works

QuitLock installs a `CGEventTap` that watches key-down events. When blocking is active and the event is ⌘Q (no Control or Option), the event is dropped before it reaches the frontmost app. Other shortcuts are untouched. Quitting QuitLock itself from its menu still works.

### About Game Mode detection

macOS does not offer a public API that tells apps when Game Mode is on. QuitLock uses the same rule macOS does: the frontmost app counts as a game if it declares the `public.app-category.*games` category **and** has a fullscreen window. Java processes (e.g. Minecraft: Java Edition) are also treated as games, because they don't declare a category.

## Uninstall

Quit QuitLock from its menu, delete `/Applications/QuitLock.app`, and remove it from the Accessibility list in System Settings.

## License

MIT
