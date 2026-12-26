# Building Touhou 8 for the 3DS

Install devkitARM, libctru, citro3d, the 3DS CMake tools, Picasso, Python 3, and Ninja. Initialize the source submodules:

```sh
git submodule update --init
```

Check out [TH06](https://github.com/ItsPoofy/th06-3ds) and [TH07](https://github.com/ItsPoofy/th07-3ds) beside this repository for the shared lettering tools. Install Node.js, Playwright with Chromium, Pillow, NumPy and certifi.

The UI exports and fonts are outside this repository. Pass their paths to CMake with `-D` options.

| CMake variable | Input |
| --- | --- |
| `TH08_MENU_ART` | Folder containing `TH08 UI.html`, the four `th08-*.png` screen exports and the converted `assets/` folder |
| `TH08_MENU_FONT`, `TH08_HUD_FONT`, `TH08_SPELL_FONT` | DFPPOP1-SB, the dialogue font and MS Gothic |
| `TH08_ENGLISH` | THPatch `lang_en` folder with `themes.js` and the TH08 translation files |
| `TH08_CURSOR_DIR` | TH06 folder containing `ascii.png` and `ascii_a.png` |
| `TH08_RING`, `TH08_SPELL_HUD` | `boss-lifebar.bin` and `spell-hud.bin` |

On Windows, set `DEVKITPRO` and `DEVKITARM`, then run:

```powershell
cmake -G Ninja -S . -B build "-DCMAKE_TOOLCHAIN_FILE=cmake/Windows3DS.cmake" "-DCMAKE_BUILD_TYPE=Release"
cmake --build build
python tools/package_cia.py build --makerom path/to/makerom.exe --bannertool path/to/bannertool.exe
```

The default build uses the pinned Prismriver submodule. To test a shared renderer change before updating that pin, pass `-DTH08_PRISMRIVER_SOURCE=<checkout>` to CMake. `TH08_PERF_TEST` is an opt-in replay profiling build; leave it off for packages.
For the HOME Menu jingle, pass `--banner-audio path/to/title-jingle.wav` to the packager. Use up to three seconds of stereo PCM16 audio at 32 kHz.

The CIA uses title ID `000400000F808000`. Build with makerom 0.18.4.

Build the converter on Windows with Python, Pillow, NumPy, PyInstaller, and the .NET Framework 4 compiler. Pass a thtk 12 directory with `thdat.exe`, `thtk.dll`, and its notices, and a VGAudio directory with `VGAudio.dll` and its MIT notice:

```powershell
python tools/build_converter.py --thtk path/to/thtk --vgaudio path/to/vgaudio --work path/to/work --dist path/to/dist
```

## Converter resources

Install the 3DS JPEG, PNG and zlib portlibs. CMake fetches OpenDSP. For an offline build, set `FETCHCONTENT_SOURCE_DIR_OPENDSP` to the matching checkout.

Run the desktop converter on the original Japanese game files first. Use its freshly generated assets folder to build the conversion index, audio parameters and supplemental resources. From the repository root, run this command before compiling the game.

```sh
python external/Prismriver/cmake/converter_resources.py 8 tools ORIGINAL_GAME_DIRECTORY CONVERTED_ASSETS_DIRECTORY build/converter/converter.bin
```

Run the following command from the game repository to prepare the download and record its size and SHA-256 in `updates.json`. Rebuild the game after changing the download.

```sh
python external/Prismriver/cmake/package_converter.py build/converter
```

Upload `build/th08-converter.bin` to the same release as the CIA and 3DSX. Both builds verify the download before conversion.
