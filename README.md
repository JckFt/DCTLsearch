<p align="center"><img src="docs/icon.png" width="128" alt="DCTLsearch icon"></p>
<h1 align="center">DCTLsearch</h1>
<p align="center">Find and apply DCTLs in DaVinci Resolve without scrolling through one endless list.</p>
<p align="center">
  <a href="../../releases/latest"><b>Download</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#troubleshooting">Troubleshooting</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>
<p align="center">
  <img alt="macOS, Apple silicon" src="https://img.shields.io/badge/macOS-Apple%20silicon-lightgrey">
  <img alt="Tested on DaVinci Resolve Studio 21.2.2" src="https://img.shields.io/badge/Resolve%20Studio-21.2.2-red">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-blue">
</p>

DCTLsearch adds a magnifying glass to the DCTL row of Resolve's **DCTL** effect:

<p align="center"><img src="docs/lens.png" width="420" alt="The magnifying glass next to the DCTL menu"></p>

It opens a window with your folders on the left, your DCTLs on the right and a search field:

<p align="center"><img src="docs/window.png" width="780" alt="The DCTLsearch window (example names)"></p>

## Features

- Search by name or folder, with several words in any order
- Browse the same folder structure as your LUT folder
- One click or <kbd>Return</kbd> applies the DCTL and closes the window; <kbd>↑</kbd> <kbd>↓</kbd> move, <kbd>Esc</kbd> closes
- The DCTL in use is marked
- Starts with Resolve; an uninstaller is included

> [!WARNING]
> **Unofficial tool, not affiliated with or supported by Blackmagic Design.** It runs a library inside Resolve: a bug
> in it, or a Resolve update, can make Resolve quit. Save your work, try it on a test project first, use at your own risk.
> It does not use Blackmagic's official scripting API to choose the DCTL: it drives Resolve's own interface from
> the inside.

## Requirements

| | |
|---|---|
| Mac | Apple silicon (Intel is not supported) |
| DaVinci Resolve | **Studio** (the DCTL effect is a Studio feature). Tested only on 21.2.2, on one Mac |
| Pages | Color; also seen working on the Edit page |
| Not tried | Other Resolve versions |

## Install

1. Download `DCTLsearch-1.0.zip` from [Releases](../../releases/latest) and unzip it.
2. Quit Resolve, then open **Install DCTLsearch** and press **Install**.
3. The app is not notarized by Apple, so macOS blocks it the first time. To allow it, open
   **System Settings › Privacy & Security** and press **Open Anyway**. Do this only if you trust the download;
   you can also [build it yourself](#build-from-source).
4. Open Resolve. Add the DCTL effect to a node: the magnifying glass is on its row.

It installs `~/Library/Application Support/DCTLsearch/`, one `DCTLsearch.scriptlib` in Resolve's user
`Fusion/Scripts` folder, and the uninstaller in Applications.

## Uninstall

Open **Applications › DCTLsearch Uninstaller** (macOS may ask you to allow it in the same way). Your DCTLs are not touched.

## Troubleshooting

**Resolve quits at start.** Delete this file, then open Resolve again:

```
~/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts/DCTLsearch.scriptlib
```

**No magnifying glass.** Check that the node has the DCTL effect, restart Resolve once, and check your Resolve version.

**A DCTL is missing.** The window lists what Resolve's own DCTL menu lists. Refresh the LUT list in Resolve's Project Settings.

Still stuck? [Open an issue](../../issues/new/choose).

## Build from source

You need DaVinci Resolve installed (the build links to its Qt) and Apple's command line tools.

```sh
zsh third_party/qt-headers.sh # downloads the Qt 5.15.2 headers (about 50 MB); installs nothing
zsh installer/make.sh         # creates dist/Install DCTLsearch.app
```

For development, `app/load.py` loads the last build into a running Resolve Studio.

## How it works

- A `.scriptlib` loads the library when Resolve starts, through Resolve's own Lua.
- A Qt application event filter notices when the effect panel changes; the panel is then looked at one turn later.
  This approach was learnt from [Unbound](https://github.com/wolfgangw/Unbound).
- The lens is an ordinary button added to the DCTL row. The window is native AppKit.
- A DCTL is chosen by its position in Resolve's menu (every `.dctl` / `.dctle` in the LUT folder, sorted by path),
  moving through the menu as a person would.

## License

[MIT](LICENSE). Qt headers are not included; they are downloaded from qt.io under their own license.
DaVinci Resolve is a trademark of Blackmagic Design.
