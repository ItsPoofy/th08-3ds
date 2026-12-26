#!/usr/bin/env python3
"""Prepare TH08 1.00d assets on Windows. The 3DS never opens the retail archives."""
import argparse
import hashlib
import re
import queue
import threading
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from PIL import Image

RETAIL = {
    "th08.dat": "9d7edf43b8ddd347cbb641836f6b5050745dd936f688daebbf9382ca557043bb",
    "thbgm.dat": "2c2ef05f9ff6f43f752dae5da519a2477372c3f8875b7b44996a8f69fdad4d89",
}
VERSION = "th08-assets-1"
BLOCK = 14336
SOUNDTRACK_FORMAT_RECORD = struct.Struct("<16siIiiHHIIHHH")
SOUNDTRACK_FORMAT_STRIDE = 52
NDSP_HEADER = struct.Struct("<7I")
NDSP_COEFFICIENT_BYTES = 64
NDSP_BLOCK_RECORD_BYTES = 24
DSP_SAMPLES_PER_FRAME = 14
DSP_BYTES_PER_FRAME = 8
STEREO_PCM_FRAME_BYTES = 4

# Version 3 ANM entry layout. Header words are indices in the 16-word record;
# the texture-present flag and next-entry byte offset are fields within it.
ANM_HEADER = struct.Struct("<16I")
ANM_FORMAT_WORD = 5
ANM_VERSION_WORD = 10
ANM_TEXTURE_OFFSET_WORD = 12
ANM_NEXT_ENTRY_WORD = 14
ANM_TEXTURE_PRESENT_OFFSET = 52
ANM_NEXT_ENTRY_OFFSET = 56
ANM_TEXTURE_HEADER = struct.Struct("<4sHHHHI")
ANM_TEXTURE_FORMATS = {1: 21, 3: 23, 5: 26}
PICA_TEXTURE_MAX = 1024
PREPARED_TEXTURE_HEADER = struct.Struct("<4s6I")
MORTON = tuple(
    sum((((x >> bit) & 1) << (bit * 2)) | (((y >> bit) & 1) << (bit * 2 + 1)) for bit in range(3))
    for y in range(8) for x in range(8)
)
FILE_NAME = re.compile(r"[a-z0-9_.-]+")
DATA = {".ecl", ".end", ".std", ".sht", ".rpy", ".txt", ".dat", ".fmt", ".ver"}


def verify_retail(directory):
    for name, expected in RETAIL.items():
        path = directory / name
        with path.open("rb") as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != expected:
                raise ValueError(f"{name} does not match the unmodified Japanese TH08 1.00d release.")


def tile(pixels, width, height):
    padded_width = max(8, 1 << (width - 1).bit_length())
    padded_height = max(8, 1 << (height - 1).bit_length())
    padded = np.zeros((padded_height, padded_width), dtype=pixels.dtype)
    padded[:height, :width] = pixels.reshape(height, width)
    rows = padded.reshape(padded_height // 8, 8, padded_width // 8, 8).transpose(0, 2, 1, 3)
    tiles = np.empty((padded_height // 8, padded_width // 8, 64), dtype=pixels.dtype)
    tiles[..., MORTON] = rows.reshape(padded_height // 8, padded_width // 8, 64)
    return padded_width, padded_height, tiles.tobytes()


def texture(path, width, height, format_id, source, keep_cpu=False):
    dtype = "<u4" if format_id == 21 else "<u2"
    source_pixels = np.frombuffer(source, dtype=dtype)
    if source_pixels.size != width * height or width > PICA_TEXTURE_MAX or height > PICA_TEXTURE_MAX or min(width, height) < 1:
        raise ValueError(f"Invalid texture dimensions in {path.name}")
    if format_id == 21:
        gpu = ((source_pixels << 8) | (source_pixels >> 24)).astype(dtype, copy=False)
    elif format_id == 26:
        gpu = ((source_pixels << 4) | (source_pixels >> 12)).astype(dtype, copy=False)
    elif format_id == 23:
        gpu = source_pixels
    else:
        raise ValueError(f"Unsupported texture format {format_id}")
    padded_width, padded_height, tiled = tile(gpu, width, height)
    with path.open("wb") as out:
        out.write(PREPARED_TEXTURE_HEADER.pack(b"P8TX", width, height, format_id, padded_width, padded_height, len(source) if keep_cpu else 0))
        out.write(tiled)
        if keep_cpu:
            out.write(source)


def image(path, output):
    with Image.open(path) as src:
        rgba = np.asarray(src.convert("RGBA"), dtype=np.uint8)
    bgra = rgba[..., [2, 1, 0, 3]].tobytes()
    texture(output / (path.name.lower() + ".p8t"), rgba.shape[1], rgba.shape[0], 21, bgra)


def resize_oversized_argb4444(pixels, width, height):
    # These spell atlases exceed PICA's texture limit. The ANM scale factors
    # preserve their original extent while the offline converter downsizes them.
    packed_pixels = np.frombuffer(pixels, dtype="<u2").reshape(height, width)
    rgba = np.stack([(packed_pixels >> shift & 15) * 17 for shift in (8, 4, 0, 12)],
                    axis=-1).astype(np.uint8)
    factor = max(width, height) // PICA_TEXTURE_MAX
    width, height = width // factor, height // factor
    resized = np.asarray(Image.fromarray(rgba).resize((width, height), Image.Resampling.BOX),
                         dtype=np.uint16)
    channels = (resized * 15 + 127) // 255
    packed = ((channels[..., 3] << 12) | (channels[..., 0] << 8) |
              (channels[..., 1] << 4) | channels[..., 2])
    return packed.astype("<u2").tobytes(), width, height


def reduce_argb8888_to_argb4444(pixels):
    packed_pixels = np.frombuffer(pixels, dtype="<u4")
    reduced = np.zeros(packed_pixels.size, dtype="<u2")
    for component in range(4):
        channel = (packed_pixels >> (component * 8)) & 255
        reduced |= (((channel * 15 + 127) // 255) << (component * 4)).astype("<u2")
    return reduced.tobytes()


def animation(path, output, textures):
    data = path.read_bytes()
    converted = bytearray()
    offset = 0
    entry_id = 0
    while offset < len(data):
        header = ANM_HEADER.unpack_from(data, offset)
        advance = header[ANM_NEXT_ENTRY_WORD]
        end = offset + advance if advance else len(data)
        if header[ANM_VERSION_WORD] != 3 or not offset + ANM_HEADER.size <= end <= len(data):
            raise ValueError(f"Invalid TH08 animation entry in {path.name}")
        if data[offset + ANM_TEXTURE_PRESENT_OFFSET]:
            texture_offset = offset + header[ANM_TEXTURE_OFFSET_WORD]
            magic, _, format_id, width, height, size = ANM_TEXTURE_HEADER.unpack_from(data, texture_offset)
            pixel_start = texture_offset + ANM_TEXTURE_HEADER.size
            pixel_end = pixel_start + size
            if (magic != b"THTX" or format_id != header[ANM_FORMAT_WORD] or
                    format_id not in ANM_TEXTURE_FORMATS or pixel_end > end):
                raise ValueError(f"Unexpected embedded texture in {path.name}")
            if any(data[pixel_end:end]):
                raise ValueError(f"Animation texture is not the final record in {path.name}")
            key = hashlib.sha256(f"{path.name.lower()}:{entry_id}".encode("ascii")).hexdigest()[:16]
            retain_cpu_pixels = path.name.lower() == "front.anm"
            pixels = data[pixel_start:pixel_end]
            if max(width, height) > PICA_TEXTURE_MAX:
                if format_id != 5:
                    raise ValueError(f"Unexpected oversized texture in {path.name}")
                pixels, width, height = resize_oversized_argb4444(pixels, width, height)
            texture(textures / (key + ".p8t"), width, height, ANM_TEXTURE_FORMATS[format_id],
                    pixels, retain_cpu_pixels)
            if format_id == 1:
                reduced = reduce_argb8888_to_argb4444(pixels)
                texture(textures / (key + "s.p8t"), width, height, 26, reduced, retain_cpu_pixels)
            entry = bytearray(data[offset:texture_offset])
            entry.extend(ANM_TEXTURE_HEADER.pack(b"THTX", 0x3843, format_id, width, height, 16))
            entry.extend(key.encode("ascii"))
            struct.pack_into("<I", entry, ANM_NEXT_ENTRY_OFFSET, len(entry) if advance else 0)
            converted.extend(entry)
        else:
            converted.extend(data[offset:end])
        offset, entry_id = end, entry_id + 1
    (output / path.name.lower()).write_bytes(converted)


def sound(path, output):
    with wave.open(str(path), "rb") as source:
        rate, channels, frames = source.getframerate(), source.getnchannels(), source.getnframes()
        pcm = source.readframes(frames)
        if source.getsampwidth() == 1:
            pcm = ((np.frombuffer(pcm, dtype=np.uint8).astype(np.int16) - 128) << 8).astype("<i2").tobytes()
        elif source.getsampwidth() != 2:
            raise ValueError(f"Unsupported sample size in {path.name}")
    if not (channels in (1, 2) and 8000 <= rate <= 48000 and 0 < frames < rate*30 and len(pcm) == frames*channels*2):
        raise ValueError(f"Invalid effect sample: {path.name}")
    if rate != 44100:
        # The same 16-tap, 256-phase Hann-windowed sinc used by the older
        # ports, evaluated by the desktop converter instead of the console.
        source = np.frombuffer(pcm, dtype="<i2").reshape(frames, channels)
        taps = np.arange(16)-7
        x = taps[None, :] - np.arange(256)[:, None]/256
        cutoff = min(1., 44100/rate)
        filters = cutoff*np.sinc(x*cutoff)*(.5+.5*np.cos(np.pi*x/8))
        filters /= filters.sum(axis=1, keepdims=True)
        count = (frames*44100+rate-1)//rate
        position = np.arange(count, dtype=np.int64)*rate
        index = position[:, None]//44100+taps
        valid = (index>=0)&(index<frames)
        weights = filters[position%44100*256//44100]*valid
        converted = np.einsum("ij,ijk->ik", weights, source[index.clip(0, frames-1)])
        peak = np.max(np.abs(converted))
        if peak > 32766:
            converted *= 32766/peak
        pcm = np.rint(converted).astype("<i2").tobytes()
        rate, frames = 44100, count
    (output / (path.stem.lower() + ".pcm")).write_bytes(struct.pack("<4sIII", b"PCM3", rate, channels, frames) + pcm)


def soundtrack_entries(directory, fmt_path):
    descriptions = fmt_path.read_bytes()
    limit = (directory / "thbgm.dat").stat().st_size
    entries = {}
    terminated = False
    for record_offset in range(0, len(descriptions), SOUNDTRACK_FORMAT_STRIDE):
        if not descriptions[record_offset]:
            terminated = True
            break
        if len(descriptions) - record_offset < SOUNDTRACK_FORMAT_STRIDE:
            raise ValueError("Truncated soundtrack format table")
        name, start, preload, loop, total, tag, channels, rate, byte_rate, align, bits, _ = SOUNDTRACK_FORMAT_RECORD.unpack_from(descriptions, record_offset)
        name = name.split(b"\0", 1)[0].decode("ascii")
        if not re.fullmatch(r"th08_\d\d[a-z]?\.wav", name) or name in entries:
            raise ValueError(f"Invalid soundtrack name: {name}")
        if (tag, channels, align, bits) != (1, 2, 4, 16) or not 8000 <= rate <= 48000 or byte_rate != rate * align:
            raise ValueError(f"Unsupported soundtrack format: {name}")
        if not 0 <= loop < total or preload < total or start < 16 or start+total > limit or any(x%4 for x in (start, loop, total)):
            raise ValueError(f"Invalid sample bounds for {name}")
        entries[name] = (start, loop, total, rate)
    if not terminated or len(entries) != 21:
        raise ValueError(f"Expected 21 terminated soundtrack entries, got {len(entries)}")
    return entries


def validate_music(output, entries):
    # Match Audio::ReadTrack's on-device structural checks before presenting
    # Assets ready. This examines headers and block metadata only, never
    # decodes the soundtrack or creates audio.
    for name, (_, loop, total, rate) in entries.items():
        path = output / Path(name).with_suffix(".ndsp").name
        if not path.is_file():
            raise ValueError(f"Missing encoded soundtrack entry: {name}")
        with path.open("rb") as track:
            header = track.read(NDSP_HEADER.size)
            if len(header) != NDSP_HEADER.size:
                raise ValueError(f"Truncated NDSP header: {name}")
            magic, version, track_rate, channels, count, loop_block, loop_end = NDSP_HEADER.unpack(header)
            if (magic, version, track_rate, channels, loop_end) != (0x5053444e, 1, rate, 2, total // STEREO_PCM_FRAME_BYTES) or not 1 <= count <= 10000 or loop_block >= count:
                raise ValueError(f"Unexpected NDSP track header: {name}")
            if len(track.read(NDSP_COEFFICIENT_BYTES)) != NDSP_COEFFICIENT_BYTES:
                raise ValueError(f"Truncated NDSP coefficients: {name}")
            offset, frame = NDSP_HEADER.size + NDSP_COEFFICIENT_BYTES + count * NDSP_BLOCK_RECORD_BYTES, 0
            for i in range(count):
                block = track.read(NDSP_BLOCK_RECORD_BYTES)
                if len(block) != NDSP_BLOCK_RECORD_BYTES:
                    raise ValueError(f"Truncated NDSP block table: {name}")
                frames, size, position = struct.unpack_from("<3I", block)
                if not 1 <= frames <= BLOCK or size != (frames + DSP_SAMPLES_PER_FRAME - 1) // DSP_SAMPLES_PER_FRAME * DSP_BYTES_PER_FRAME or position != offset or (i == loop_block and frame != loop // STEREO_PCM_FRAME_BYTES):
                    raise ValueError(f"Invalid NDSP block {i}: {name}")
                offset += size * 2
                frame += frames
            if frame != loop_end or path.stat().st_size != offset:
                raise ValueError(f"Incorrect NDSP track extent: {name}")


def soundtrack(directory, fmt_path, prepare_music, work, output):
    wav_dir, loop_dir = work / "waves", work / "loops"
    wav_dir.mkdir(exist_ok=True)
    loop_dir.mkdir(exist_ok=True)
    entries = soundtrack_entries(directory, fmt_path)
    with (directory / "thbgm.dat").open("rb") as bgm:
        for name, (start, loop, total, rate) in entries.items():
            bgm.seek(start)
            with wave.open(str(wav_dir / name), "wb") as out:
                out.setparams((2, 2, rate, total//4, "NONE", "not compressed"))
                remaining = total
                while remaining:
                    chunk = bgm.read(min(remaining, 1 << 20))
                    if not chunk:
                        raise EOFError(name)
                    out.writeframesraw(chunk)
                    remaining -= len(chunk)
            (loop_dir / (Path(name).stem + ".pos")).write_bytes(struct.pack("<II", loop//4, total//4))
    output.mkdir(exist_ok=True)
    subprocess.run([str(prepare_music), str(wav_dir), str(loop_dir), str(output)], check=True, creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == 'win32' else 0)
    validate_music(output, entries)


def convert(directory, target, thdat, prepare_music, work, audio_only=False, prepared_audio=None):
    verify_retail(directory)
    raw = work / "retail"
    raw.mkdir(exist_ok=True)
    if not (raw / "thbgm.fmt").exists() or not audio_only:
        subprocess.run([str(thdat), "-x8", str(directory / "th08.dat")], cwd=raw, check=True, creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == 'win32' else 0)
    if audio_only:
        soundtrack(directory, raw / "thbgm.fmt", prepare_music, work, target)
        return
    if target.exists():
        raise FileExistsError(f"Output already exists: {target}. Choose a fresh folder.")
    partial = target.with_name(target.name + ".partial")
    partial.mkdir()
    try:
        textures = partial / "textures"
        textures.mkdir()
        for path in sorted(raw.iterdir()):
            name = path.name.lower()
            if not path.is_file() or not FILE_NAME.fullmatch(name):
                raise ValueError(f"Unexpected archive entry: {path.name}")
            extension = path.suffix.lower()
            if extension == ".anm":
                animation(path, partial, textures)
            elif extension in (".png", ".jpg"):
                image(path, partial)
            elif extension == ".wav":
                sound(path, partial)
            elif extension in DATA:
                shutil.copyfile(path, partial / name)
        if prepared_audio:
            entries = soundtrack_entries(directory, raw / "thbgm.fmt")
            validate_music(prepared_audio, entries)
            shutil.copytree(prepared_audio, partial / "music")
            validate_music(partial / "music", entries)
        else:
            soundtrack(directory, raw / "thbgm.fmt", prepare_music, work, partial / "music")
        with (directory / "thbgm.dat").open("rb") as bgm:
            (partial / "soundtrack-header.bin").write_bytes(bgm.read(16))
        (partial / "asset-version.txt").write_bytes((VERSION + "\n").encode("ascii"))
        partial.rename(target)
    except BaseException:
        shutil.rmtree(partial, ignore_errors=True)
        raise
    print(f"Assets ready: {target}")


def parser():
    path = Path(getattr(sys, "_MEIPASS", Path(__file__).parent)) / "helper"
    app = argparse.ArgumentParser(description=__doc__)
    app.add_argument("--game", required=True, type=Path)
    app.add_argument("--output", required=True, type=Path)
    app.add_argument("--thdat", type=Path, default=path / "thdat.exe")
    app.add_argument("--prepare-music", type=Path, default=path / "PrepareMusic.exe")
    app.add_argument("--work", type=Path)
    app.add_argument("--audio-only", action="store_true", help=argparse.SUPPRESS)
    app.add_argument("--prepared-audio", type=Path, help=argparse.SUPPRESS)
    return app


def launch_gui():
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk

    root = tk.Tk()
    root.withdraw()
    game = filedialog.askdirectory(title="Select your Touhou 8 1.00d folder")
    if not game:
        return
    folder = filedialog.askdirectory(title="Select a writable folder for the converted assets")
    if not folder:
        return
    output = Path(folder).resolve() / "assets"
    args = parser().parse_args(["--game", game, "--output", str(output)])
    root.title("TH08 Asset Converter")
    root.resizable(False, False)
    root.protocol("WM_DELETE_WINDOW", lambda: None)
    ttk.Label(root, text="Preparing your TH08 textures and soundtrack…", padding=16).pack()
    bar = ttk.Progressbar(root, mode="indeterminate", length=260)
    bar.pack(pady=(0, 16))
    bar.start()
    root.deiconify()
    results = queue.Queue()

    def work():
        try:
            with tempfile.TemporaryDirectory(prefix="th08-converter-") as temp:
                convert(args.game.resolve(), output, args.thdat, args.prepare_music, Path(temp))
            results.put(None)
        except Exception as exc:
            results.put(str(exc))

    def check():
        try:
            result = results.get_nowait()
        except queue.Empty:
            root.after(150, check)
            return
        bar.stop()
        if result is None:
            messagebox.showinfo("TH08 Asset Converter", f"Assets ready:\n{output}")
        else:
            messagebox.showerror("TH08 Asset Converter", result)
        root.destroy()

    threading.Thread(target=work, daemon=True).start()
    root.after(150, check)
    root.mainloop()


def main():
    if len(sys.argv) == 1 and getattr(sys, "frozen", False):
        launch_gui()
        return
    args = parser().parse_args()
    if args.work:
        args.work.mkdir(parents=True, exist_ok=True)
        convert(args.game.resolve(), args.output.resolve(), args.thdat.resolve(), args.prepare_music.resolve(),
                args.work.resolve(), args.audio_only, args.prepared_audio)
    else:
        with tempfile.TemporaryDirectory(prefix="th08-converter-") as temp:
            convert(args.game.resolve(), args.output.resolve(), args.thdat.resolve(), args.prepare_music.resolve(),
                    Path(temp), args.audio_only, args.prepared_audio)


if __name__ == "__main__":
    main()
