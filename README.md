# Touhou 8 for the 3DS

<img src="packaging/icon.png" width="48" height="48" alt="Touhou 8 icon" />

Touhou 8 for the 3DS is a port of **Touhou Eiyashou ~ Imperishable Night** for Old and New Nintendo 3DS and 2DS based on [Ritosa2333/th08](https://github.com/Ritosa2333/th08).

## Features

- Adjust stage depth with the 3D slider.
- Turn on **Catch Up** to recover lost time when frames run late.
- Choose whether to apply fixes for original gameplay bugs.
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

## Installation

### Drag and drop (CIA)

Install `th08.cia` from the [latest release](https://github.com/ItsPoofy/th08-3ds/releases/latest) or scan the release QR code with FBI. Conversion on the 3DS may take much longer than [conversion on Windows](#convert-on-windows). Keep the console connected to power.

Drag the original files into an empty `/3ds/th08/assets/` folder on the SD card. Copy `th08.dat` and `thbgm.dat` directly into that folder.

Launch the game and press **A** to convert.

After verification, the game moves the original files to `/3ds/th08/backup/`. Press **A** to keep them or **X** twice to delete them. Keep a copy on your PC.

[OpenDSP](https://github.com/Cellenseres/OpenDSP) supplies the audio firmware.

### Convert on Windows

1. Download `TH08-Asset-Converter.exe` and either `th08.cia` or `th08.3dsx` from the [latest release](https://github.com/ItsPoofy/th08-3ds/releases/latest). Run the converter on your PC and select the folder containing `th08.dat` and `thbgm.dat`.
2. Choose a writable output folder and wait for **Assets ready**.
3. Copy the generated `assets` folder to `/3ds/th08/assets/` on your SD card. You can also transfer files wirelessly with [FTPD](https://github.com/mtheall/ftpd).

Choose how to launch the game.

- **Homebrew Launcher:** Copy `th08.3dsx` to `/3ds/th08/`.
- **HOME Menu:** Install `th08.cia` with FBI from your SD card.

## Updates

Open **Option > Check for Updates** and press A to install the update.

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

Touhou 8 uses [Prismriver](https://github.com/ItsPoofy/Prismriver), a shared engine for future Touhou ports.

See the [build instructions](docs/build.md) for the required artwork, fonts and tools.

## Credits

- ZUN / Team Shanghai Alice (original game)
- SteinsGateON and [Ritosa2333/th08](https://github.com/Ritosa2333/th08) (portable engine)
- ItsPoofy (3DS port)
- [thprac](https://github.com/touhouworldcup/thprac) (Custom Practice reference)
- [Touhou Patch Center](https://www.thpatch.net/wiki/Th08) (English translation)
