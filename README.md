# Touhou 8 for the 3DS

<img src="packaging/icon.png" width="48" height="48" alt="Touhou 8 icon" />

Touhou 8 for the 3DS is a port of **Touhou Eiyashou ~ Imperishable Night** for Old and New Nintendo 3DS and 2DS systems. It builds on [Ritosa2333/th08](https://github.com/Ritosa2333/th08).

## Features

- Start Custom Practice at a stage section, boss attack, spell card or specific frame.
- Play in the original 4:3 layout or use a layout with a larger playfield on the top screen.
- Show lives and bombs in the sidebar, above the Human/Youkai gauge or in both places.
- Remap controls and set shooting and focus to toggle on a button press.
- Show circular boss health bars, rank and frame rate.
- Play in Japanese or English, including dialogue, spell names and Music Room commentary.

See [new features and settings](docs/features.md).

## Requirements

- A homebrew-enabled 3DS or 2DS.
- The original Japanese **Imperishable Night 1.00d** with unmodified `th08.dat` and `thbgm.dat` files.
- A Windows PC to run the asset converter.
- DSP firmware dumped on your console for audio. See [3DS Hacks Guide](https://3ds.hacks.guide/finalizing-setup.html).

## Installation

1. Run `TH08-Asset-Converter.exe` on Windows. Select the original Japanese TH08 1.00d folder containing `th08.dat` and `thbgm.dat`, then choose a writable output folder.
2. When the converter says **Assets ready**, copy its `assets` folder to `/3ds/th08/assets/` on the SD card.
3. Copy `th08.3dsx` to `/3ds/th08/` for the Homebrew Launcher, or install `th08.cia` for the HOME Menu. Audio on hardware requires the homebrew DSP firmware.

## Updates

Open **Option > Check for Updates** and press A to install. If a download stops, check again to resume it.

## Controls

| Input | Default action |
| --- | --- |
| D-pad / Circle Pad | Move |
| A | Shoot / confirm |
| B | Bomb / back |
| L | Focus |
| Y | Skip dialogue |
| START | Pause |
| SELECT | Quit |

Change bindings in **Option > Controls > Key Config**.

## Reporting bugs

Report problems in [Issues](https://github.com/ItsPoofy/th08-3ds/issues). Include your console model or emulator version, the build you used, and the steps to reproduce the problem. For crashes, attach `/3ds/th08/startup.log` and a Luma crash dump if available.

## Building from source

Touhou 8 uses [Prismriver](https://github.com/ItsPoofy/Prismriver) for rendering and [Bunbunmaru](https://github.com/ItsPoofy/Bunbunmaru) for updates.

See the [build instructions](docs/build.md) for the required artwork, fonts and tools.

## Credits

- ZUN / Team Shanghai Alice (original game)
- SteinsGateON and [Ritosa2333/th08](https://github.com/Ritosa2333/th08) (portable engine)
- ItsPoofy (3DS port)
- [thprac](https://github.com/touhouworldcup/thprac) (Custom Practice reference)
- [Touhou Patch Center](https://www.thpatch.net/wiki/Th08) (English translation)
