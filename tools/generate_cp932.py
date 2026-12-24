import pathlib
import struct
import sys

values = []
for index in range(65536):
    raw = index.to_bytes(1 if index < 256 else 2, "big")
    try:
        decoded = raw.decode("cp932")
        values.append(ord(decoded) if len(decoded) == 1 else 0x30FB)
    except UnicodeDecodeError:
        values.append(0x30FB)

packed = struct.pack("<65536H", *values)
with pathlib.Path(sys.argv[1]).open("w", encoding="ascii") as file:
    file.write("#pragma once\ninline constexpr unsigned char th08Cp932[] = {\n")
    for start in range(0, len(packed), 32):
        file.write(",".join(map(str, packed[start:start+32])) + ",\n")
    file.write("};\n")
