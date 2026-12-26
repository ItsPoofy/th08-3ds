"""Package the asset-free ELF for a homebrew-enabled Nintendo 3DS."""
import argparse
import json
import hashlib
from pathlib import Path
import struct
import subprocess
import tempfile
import wave

def verify_standard_build(build):
    cache = build / "CMakeCache.txt"
    required = {"TH08_PERF_TEST", "TH08_MENU_AUDIT"}
    flags = {}
    if not cache.is_file():
        raise ValueError("CMakeCache.txt is required to verify a standard TH08 build.")
    for line in cache.read_text(encoding="utf-8").splitlines():
        key, separator, value = line.partition("=")
        name, colon, kind = key.partition(":")
        if name not in required:
            continue
        if not separator or not colon or kind != "BOOL" or name in flags:
            raise ValueError(f"Invalid CMake build option: {name}")
        flags[name] = value
    if set(flags) != required or any(flags[name] != "OFF" for name in required):
        raise ValueError("Package only a standard build with TH08_PERF_TEST=OFF and TH08_MENU_AUDIT=OFF.")


parser = argparse.ArgumentParser()
parser.add_argument('build', type=Path)
parser.add_argument('--makerom', default='makerom')
parser.add_argument('--banner-audio', type=Path, help='Stereo WAV for the HOME Menu')
parser.add_argument('--bannertool', default='bannertool')
config = json.loads((Path(__file__).resolve().parents[1] / "updates.json").read_text())
parser.add_argument('--version', default=config["version"], choices=[config["version"]])
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
build = args.build.resolve()
verify_standard_build(build)
title_id = int(config["title"], 0)
major, minor, patch = map(int, args.version.split('.'))
version = major << 10 | minor << 4 | patch
with tempfile.TemporaryDirectory(prefix='th08-banner-') as temporary:
    audio = args.banner_audio
    if audio is None:
        # Allow asset-free builds without a private soundtrack.
        audio = Path(temporary)/'silence.wav'
        with wave.open(str(audio), 'wb') as wav:
            wav.setparams((2, 2, 32000, 3200, 'NONE', 'not compressed'))
            wav.writeframes(bytes(12800))
    with wave.open(str(audio), 'rb') as wav:
        if wav.getnchannels() != 2 or wav.getsampwidth() != 2 or not 0 < wav.getnframes() <= 3 * wav.getframerate():
            raise ValueError('Expected up to three seconds of stereo PCM16 banner audio.')
    subprocess.run([args.bannertool, 'makebanner', '-i', str(root/'packaging/banner.png'),
                    '-a', str(audio), '-o', str(build/'th08.bnr')], check=True)
converter = build/'converter'
spec = root/'packaging/th08.rsf'
if (converter/'converter.bin').is_file():
    if set(converter.iterdir()) != {converter/'converter.bin'}:
        raise ValueError('Only converter.bin may be included in the converter RomFS')
    # makerom builds the CIA's IVFC hash levels from the directory.
    settings = spec.read_text(encoding='utf8')
    spec = build/'converter.rsf'
    spec.write_text(settings + '\nRomFs:\n  RootPath: "' + converter.as_posix() + '"\n', encoding='utf8')
subprocess.run([args.makerom, '-f', 'cia', '-o', str(build/'th08.cia'), '-rsf', str(spec),
                '-target', 't', '-elf', str(build/'th08.elf'), '-icon', str(build/'th08.smdh'),
                '-banner', str(build/'th08.bnr'), '-ver', str(version)], check=True)
with (build/'th08.cia').open('rb') as cia:
    header, _, _, certificates, ticket, tmd_size = struct.unpack('<IHHIII', cia.read(20))
    tmd = sum((size + 63) & ~63 for size in (header, certificates, ticket))
    cia.seek(tmd + 0x18c)
    title = int.from_bytes(cia.read(8), 'big')
    cia.seek(tmd + 0x1dc)
    if title != title_id or int.from_bytes(cia.read(2), 'big') != version:
        raise ValueError('Unexpected CIA title or version. Use makerom v0.18.4.')

    # The app:4 preset overrides the service list in the RSF. Check both
    # the program and its access descriptor in the finished CIA.
    content = tmd + ((tmd_size + 63) & ~63)
    cia.seek(content + 0x100)
    if cia.read(4) != b'NCCH':
        raise ValueError('Missing NCCH header')
    for offset in (0x250, 0x650):
        cia.seek(content + 0x200 + offset)
        services = {cia.read(8).rstrip(b'\0') for _ in range(34)}
        missing = {b'fs:USER', b'gsp::Gpu', b'hid:USER', b'dsp::DSP',
                   b'ac:u', b'soc:U', b'ps:ps', b'am:net'} - services
        if missing:
            raise ValueError(f'Missing required services: {sorted(missing)}')
# TH08 embeds its interface in both executables. Converted game data stays on SD.
lines = [f"BUN1 {config['game']} {config['version']} {config['format']}"]
for extension in ("3dsx", "cia"):
    binary = build / f"{config['game']}.{extension}"
    with binary.open("rb") as stream:
        if extension == "3dsx":
            header = stream.read(44)
            if header[:4] != b"3DSX" or (struct.unpack_from("<H", header, 4)[0] >= 44
                                        and struct.unpack_from("<I", header, 40)[0]):
                raise ValueError("Expected the standard TH08 3DSX")
            stream.seek(0)
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    lines.append(f"{digest} {binary.stat().st_size} {binary.name}")
(build / "bunbunmaru.txt").write_bytes(("\n".join(lines) + "\n").encode("ascii"))
print(build / "th08.cia")
