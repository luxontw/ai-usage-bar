# AI Usage Bar  [![Build](https://github.com/luxontw/ai-usage-bar/actions/workflows/build.yml/badge.svg)](https://github.com/luxontw/ai-usage-bar/actions/workflows/build.yml) [![Latest release](https://img.shields.io/github/v/release/luxontw/ai-usage-bar)](https://github.com/luxontw/ai-usage-bar/releases/latest) [![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black)](#download-and-install)

English | [Chinese](README.zh-TW.md)

<p align="center">
  <img src="Resources/Screenshots/screenshot.png" alt="AI Usage Bar in the menu bar, with its menu open" width="560">
</p>

## Download and install

> [!NOTE]
> Requires macOS 13 or later. Sign in to Codex CLI and Claude Code first.

**Install**: download **AIUsageBar.dmg** from [Releases](https://github.com/luxontw/ai-usage-bar/releases/latest)
and move AI Usage Bar to the Applications folder.

**First launch**: the app is not notarized by Apple, so run this once in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/AIUsageBar.app
```

**Update**: quit the app, replace the old version in the Applications folder with the new one, and run the
command above again.

## Install with a command

```sh
curl -fL https://github.com/luxontw/ai-usage-bar/releases/latest/download/AIUsageBar.zip -o /tmp/AIUsageBar.zip \
  && { pkill -x AIUsageBar; sleep 1; rm -rf /Applications/AIUsageBar.app; } \
  && ditto -x -k /tmp/AIUsageBar.zip /Applications && open /Applications/AIUsageBar.app
```

To update, run the same command again.

## Uninstall

Turn off "Open at Login" in the menu and choose "Quit", then delete `AIUsageBar.app`,
`~/Library/Logs/AIUsageBar.log` and `~/Library/Application Support/AIUsageBar`.

## Usage

On first launch, allow location access (for the weather), and choose "Always Allow" when the keychain asks
about "Claude Code-credentials".

- Hover over an item to see the details
- Click any item to open the menu
- Hover over a section title to see "Turn off" or "Turn on", then click to toggle it
- Hover over a usage line to see when it resets

## Development

> [!NOTE]
> Requires Xcode or the Command Line Tools (`xcode-select --install`).

### Project structure

```text
build.sh          Build, install, diagnose and launch
scripts/          Build the macOS app, package release files, generate release notes and the app icon
Resources/        App icon resources, interface text
icons/            Custom logos
Sources/
  App/            Entry point, menu, data shared between processes
  Usage/          Codex and Claude usage
  Weather/        Location and weather
  Drawing/        Menu bar drawing, logo images
  Support/        Logging, commands, HTTP, interface text, hints
```

### Building from source

```sh
bash build.sh
```

Installs the app to `/Applications/AIUsageBar.app` (or to `~/Applications` if `/Applications` isn't
writable). The app writes its log to `app.log` in the repository folder and reads custom logos from
`icons/`; after moving the repository folder, run `build.sh` again so the app uses the new location.

### Diagnostics

```sh
/Applications/AIUsageBar.app/Contents/MacOS/AIUsageBar --diagnose
```

Finds the codex and claude commands, loads the logos, and fetches the weather and usage.

---
<p align="center">
  <img src="Resources/AppIcon/AppIcon.png" alt="AI Usage Bar icon" height="150">
  <br>
  Weather, Codex usage and Claude usage in the menu bar.
</p>
