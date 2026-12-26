"""Build English text replacements at the original TH08 message offsets."""
import json
import struct
import sys
from pathlib import Path


def groups(data, entry):
    offset = struct.unpack_from("<I", data, 4 + entry * 4)[0]
    boxes = {}
    previous = None
    while offset < len(data):
        time, opcode, size = struct.unpack_from("<HBB", data, offset)
        if not opcode:
            break
        end = offset + 4 + size
        if opcode in (3, 16, 19, 20):
            if previous != time:
                number = 0
                while f"{time}_{number}" in boxes:
                    number += 1
                key = f"{time}_{number}"
                boxes[key] = []
            boxes[key].append((offset, end))
            previous = time
        else:
            previous = None
        offset = end
    return boxes


def replace_box(data, spans, lines):
    result = bytearray()
    for index, line in enumerate(lines):
        start, _ = spans[min(index, len(spans) - 1)]
        time, opcode = struct.unpack_from("<HB", data, start)
        prefix = b""
        if opcode == 3:
            color, row = struct.unpack_from("<hh", data, start + 4)
            prefix = struct.pack("<hh", color, row + max(0, index + 1 - len(spans)))
        text = line.partition("\x14")[0].translate(str.maketrans({"’": "'", "”": '"', "…": "...", "—": "--"}))
        raw = text.encode("ascii") + b"\0"
        raw += bytes(-len(raw) % 4)
        payload = prefix + bytes(c ^ 0x77 for c in raw)
        result.extend(struct.pack("<HBB", time, opcode, len(payload)) + payload)
    return result


def compile_messages(folder, assets, output):
    scripts = sorted(folder.glob("msg*.dat.jdiff"))
    if not scripts:
        raise ValueError("Missing TH08 English message files")
    with output.open("w", encoding="ascii") as header:
        print("constexpr Replacement translations[] = {", file=header)
        for script in scripts:
            data = (assets / script.stem).read_bytes()
            changes = {}
            for entry, boxes in json.loads(script.read_text("utf-8-sig")).items():
                original = groups(data, int(entry))
                for key, box in boxes.items():
                    spans = original[key.replace("_h1_", "_")]
                    changes[spans[0][0]] = (spans[-1][1], replace_box(data, spans, box["lines"]))
            for start, (end, payload) in sorted(changes.items()):
                text = "".join(f"\\x{byte:02x}" for byte in payload)
                print(f'{{"{script.stem}", {len(data)}, {start}, {end}, {len(payload)}, "{text}"}},', file=header)
        print("};", file=header)


if __name__ == "__main__":
    compile_messages(*map(Path, sys.argv[1:]))
