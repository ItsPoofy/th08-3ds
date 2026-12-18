# Touhou 8 for Nintendo 3DS

A native port of Touhou 8: Imperishable Night 1.00d. The first build starts directly in Stage 1 on Normal with the Border Team. Audio, menus, saves, and full-game progression are pending.

## Start Stage 1

1. Copy the built `th08.3dsx` and your own TH08 1.00d `th08.dat` into `/3ds/th08/` on the SD card.
2. Launch the port from the Homebrew Launcher.

Use the D-pad to move, A to shoot, B to bomb, L or R to focus, and Start to exit.

## Build

Install devkitARM, libctru, citro3d, the 3DS CMake tools, Picasso, Python 3, and Ninja. Initialize the submodules:

```sh
git submodule update --init
```

On Windows, set `DEVKITPRO` and `DEVKITARM` to your SDK and toolchain directories, then run:

```powershell
cmake -G Ninja -S . -B build "-DCMAKE_TOOLCHAIN_FILE=cmake/Windows3DS.cmake" "-DCMAKE_BUILD_TYPE=Release"
cmake --build build
```

## Source

The game logic and archive reader come from the [portable TH08 reimplementation](https://github.com/Ritosa2333/th08) by SteinsGateON, published by Ritosa2333 under MIT. [Prismriver](https://github.com/ItsPoofy/Prismriver) renders the stage and HUD on PICA200. Original game data and music belong to Team Shanghai Alice.
