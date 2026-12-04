<p align="center"><img src="docs/logo.png" alt="MacStack logo" width="120"></p>

<h1 align="center">MacStack</h1>

<p align="center">Groups of apps in the macOS Dock.<br><a href="https://merletlouis1-png.github.io/MacStack/">Try the live demo</a></p>

<p align="center">
  <a href="https://github.com/merletlouis1-png/MacStack/stargazers"><img src="https://img.shields.io/github/stars/merletlouis1-png/MacStack?style=for-the-badge&logo=github&label=Star%20MacStack&color=ff4d2e&labelColor=111111" alt="Star MacStack on GitHub"></a>
  <a href="https://github.com/merletlouis1-png/MacStack/releases/latest/download/MacStack.dmg"><img src="https://img.shields.io/badge/Download-MacStack.dmg-ffffff?style=for-the-badge&labelColor=111111" alt="Download MacStack.dmg"></a>
</p>

<p align="center"><sub>Like it? Press <b>Star</b> at the top right of this page, it takes one click and helps a lot.</sub></p>

Each group, called a *dock*, gets its own icon in the Dock. One click opens a floating card with its apps, without launching anything: a single MacStack app runs in the background for all your docks.

<p align="center"><img src="docs/screenshot.png" alt="A MacStack dock open above the macOS Dock" width="720"></p>

## How it works in 10 seconds

<p align="center"><img src="docs/how-it-works.svg" alt="Animation: click a dock, its card rises above the Dock, open another dock and the card glides over, click an app and it launches" width="760"></p>

## Features

- **Several docks, one app.** Each dock is a separate icon in the Dock, with its own logo (a colored symbol, or a grid of its first four apps).
- **Instant open.** A click sends a small `.dockstack` file to MacStack, which is already running. Nothing loads.
- **Minimal card.** A single row of apps above the icon, on a glass background that follows the accessibility settings (reduced transparency, increased contrast, reduced motion).
- **Background app.** MacStack lives in the menu bar (top right) and has no icon of its own in the Dock; only your docks appear there.
- **Dock at the bottom, left or right,** and compatible with Dock auto-hide: the Dock stays visible while a card is open, then both slide away together.
- **Natural dismissal.** The card closes when the cursor leaves it (0.1 s by default), when you click elsewhere, when you switch apps, or on Esc.
- **Adding apps.** Drag an app from the Dock or Finder onto the open card, or use the settings.

## Install

Requirements: macOS 14 or later. Building from source also needs Xcode 16 or later.

### One command (no macOS warning)

```bash
curl -fsSL https://raw.githubusercontent.com/merletlouis1-png/MacStack/main/install.sh | bash
```

`curl` does not mark the download as quarantined, so Gatekeeper has nothing to block. The script downloads the latest DMG, copies MacStack to `/Applications` and opens it. [Read the script](install.sh) first if you like.

### From the DMG

<p align="center"><img src="docs/dmg.png" alt="The MacStack disk image: drag the app onto the Applications shortcut" width="480"></p>

1. [Download MacStack.dmg](https://github.com/merletlouis1-png/MacStack/releases/latest/download/MacStack.dmg) (universal: Apple Silicon and Intel). All versions are on the [Releases](https://github.com/merletlouis1-png/MacStack/releases) page.
2. Open it and drag MacStack onto the Applications shortcut.
3. macOS will say it cannot verify the app (see below).

### macOS says it can't verify MacStack

MacStack is not notarized by Apple, because that requires a paid Apple Developer account. A browser-downloaded copy is therefore stopped by Gatekeeper on first launch. Pick one of these:

| Option | How |
|---|---|
| **Open Anyway** (macOS 15 and later) | Try to open the app once, then go to System Settings, Privacy & Security, scroll down and click **Open Anyway** next to MacStack. |
| **Right-click, Open** (macOS 14) | Right-click MacStack, choose **Open**, then **Open** again. |
| **Terminal** | `xattr -dr com.apple.quarantine /Applications/MacStack.app` then open it normally. |
| **One-command installer** | The script above: no download flag, so no prompt at all. |
| **Build from source** | An app you build yourself is never quarantined. See below. |

### From source

```bash
git clone https://github.com/merletlouis1-png/MacStack.git
cd MacStack
xcodebuild -project DockStack.xcodeproj -scheme DockStack -configuration Release build
```

Then copy `MacStack.app` (from Xcode's build folder) to `~/Applications` and launch it.

## First launch

MacStack asks for two permissions:

| Permission | Why |
|---|---|
| **Accessibility** | Find the position of the clicked icon in the Dock, to anchor the card on it. Without it, the card follows the cursor. |
| **Control of System Events** | Pause Dock auto-hide while a card is open, then restore it. Not needed if your Dock does not auto-hide. |

The app is not sandboxed: reading the Dock through Accessibility is not possible inside the sandbox.

## Usage

1. Open **Gérer les docks…** from the menu bar icon to create a dock and pick its name, logo and color.
2. Add apps: drop them on the open card, or use the dock's app list in the settings.
3. Click the dock's icon in the Dock to open its card, then click an app to launch it.

The settings also let you change the icon size, show app names, and adjust the hide delay (0.1 to 3 s). The interface is currently in French.

## How it works

For each dock, MacStack writes a `<name>.dockstack` file in `~/Library/Application Support/DockStack/Docks/`, gives it the dock's logo as its icon, and pins it in the Dock's apps. MacStack is registered as the app that opens this file type, so a click on the tile reaches the app that is already running. The Dock is restarted only when a dock is created, renamed or given a new logo.

More details in [ARCHITECTURE.md](ARCHITECTURE.md).

## Known limitations

- Apps launched from a dock show up like any other open app in the Dock: macOS has no clean way to hide them.
- The Dock cannot be widened live to unroll apps next to the icon: it has to be restarted, which is not smooth. The floating card is the chosen solution.
- The bundle identifier `com.example.DockStack` and the `DockStack` data folder keep the project's former name, to preserve existing settings.

## Contributing and bug reports

Want to improve MacStack, suggest an idea or fix something? I'm all ears.

- **A bug:** open an [issue](https://github.com/merletlouis1-png/MacStack/issues/new) with your macOS version, the Dock position (bottom, left, right), whether it auto-hides, and the steps to reproduce.
- **An idea or an improvement:** open an issue to discuss it, or send a pull request directly.
- **A question:** issues are the place for that too.

## License

[PolyForm Noncommercial 1.0.0](LICENSE). You may use, read, modify and share the code for personal, study, research or nonprofit purposes. **Reusing the code to resell it or to profit from it commercially is prohibited.** For any other use, open an issue.

This is therefore not an "open source" license in the strict sense: the code is available and reusable, but not for commercial use.

## Fully vibe coded

MacStack was **entirely vibe coded**: written with an AI, through iterations and trials on a real Dock, without review by an experienced developer. It may contain bugs, dead code or questionable choices. The software is provided as is, without warranty (see the license). Feedback, fixes and code reviews are welcome.
