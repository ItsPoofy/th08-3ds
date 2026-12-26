# Touhou 8 for the 3DS

<img src="packaging/icon.png" width="48" height="48" alt="Touhou 8 icon" />

Touhou 8 for the 3DS is a port of **Touhou Eiyashou ~ Imperishable Night** for Old and New Nintendo 3DS and 2DS based on [Ritosa2333/th08](https://github.com/Ritosa2333/th08).

## Features

- Custom Practice
- 3D stereoscopic mode
- Enlarged playfield layout
- Sidebar and playfield lives and bombs
- Circular boss health bars
- English dialogue, spell names and Music Room commentary

[New features and settings](docs/features.md)

> [!IMPORTANT]
> Fixes for bugs in the original game can cause replays recorded on the 3DS to desync on PC. Turn **Gameplay Bug Fixes** off before recording for PC. The port automatically disables these fixes when playing original PC replays. See [New features](docs/features.md#gameplay-bug-fixes) for the full list.

## Requirements

- A homebrew-enabled 3DS or 2DS.
- The original Japanese **Imperishable Night 1.00d** with unmodified `th08.dat` and `thbgm.dat` files.

## Installation

### Drag and drop (CIA or 3DSX)

[Download the latest release](https://github.com/ItsPoofy/th08-3ds/releases/latest). Install `th08.cia` with FBI or copy `th08.3dsx` to `/3ds/th08/` for the Homebrew Launcher.

Drag the original files into an empty `/3ds/th08/assets/` folder on the SD card. Copy `th08.dat` and `thbgm.dat` directly into that folder.

Launch the game and press **A**. The game downloads `th08-converter.bin` over Wi-Fi and converts the files on the 3DS. An interrupted download resumes on the next attempt. Conversion on the console may take much longer than [conversion on Windows](#convert-on-windows-optional).

After verification, the game moves the original files to `/3ds/th08/backup/`. Press **A** to keep them or **X** twice to delete them.

[OpenDSP](https://github.com/Cellenseres/OpenDSP) supplies the audio firmware.

### Convert on Windows (optional)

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
