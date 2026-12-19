"""Export the RPG Maker XP Marshal subset as JSON without loading Ruby code."""

import json
import struct
import zlib
from io import BytesIO

from source import ROOT, write


def rgss(name, data):
    if name == "Table":
        dim, x, y, z, count = struct.unpack_from("<5I", data)
        if count != x * y * z or len(data) != 20 + 2 * count:
            raise ValueError("Invalid RGSS Table size")
        return {
            "class": name,
            "dim": dim,
            "xsize": x,
            "ysize": y,
            "zsize": z,
            "data": list(struct.unpack_from(f"<{count}h", data, 20)),
        }
    if name in ("Color", "Tone"):
        keys = ("red", "green", "blue", "alpha" if name == "Color" else "gray")
        return {"class": name, **dict(zip(keys, struct.unpack("<4d", data)))}
    raise ValueError(f"Unknown RGSS object {name}")


class MarshalReader:
    def __init__(self, data):
        self.stream = BytesIO(data)
        self.symbols = []
        self.objects = []

    def take(self, n):
        data = self.stream.read(n) if n >= 0 else b""
        if len(data) != n:
            raise ValueError("Invalid Marshal length")
        return data

    def number(self):
        n = int.from_bytes(self.take(1), "little", signed=True)
        if abs(n) > 4:
            return n - 5 if n > 0 else n + 5
        value = int.from_bytes(self.take(abs(n)), "little")
        return value - (1 << (-8 * n)) if n < 0 else value

    def read(self):
        tag = self.take(1)
        if tag == b"0":
            return None
        if tag in (b"T", b"F"):
            return tag == b"T"
        if tag == b"i":
            return self.number()
        if tag == b":":
            self.symbols.append(self.take(self.number()).decode())
            return self.symbols[-1]
        if tag == b";":
            return self.symbols[self.number()]
        if tag == b"@":
            return self.objects[self.number()]

        # Containers receive their reference index before their children.
        index = len(self.objects)
        self.objects.append(None)
        if tag == b'"':
            value = self.take(self.number())
        elif tag == b"[":
            value = [self.read() for _ in range(self.number())]
        elif tag == b"{":
            value = {self.read(): self.read() for _ in range(self.number())}
        elif tag == b"o":
            value = {"class": self.read()}
            for _ in range(self.number()):
                key = self.read().removeprefix("@")
                value[key] = self.read()
        elif tag == b"u":
            value = rgss(self.read(), self.take(self.number()))
        else:
            raise ValueError(f"Unsupported Marshal tag {tag!r} at {self.stream.tell()-1}")
        self.objects[index] = value
        return value


def decode(path):
    reader = MarshalReader(path.read_bytes())
    if reader.take(2) != b"\x04\x08":
        raise ValueError(f"Invalid Marshal version in {path}")
    data = reader.read()
    if reader.stream.read(1):
        raise ValueError(f"Trailing bytes in {path}")
    if path.stem == "Scripts":
        for entry in data:
            entry[2] = zlib.decompress(entry[2])
    # Resolve byte strings and turn integer event IDs into JSON object keys.
    return json.loads(json.dumps(data, default=bytes.decode))


def stable_fields(data, previous):
    # XP reorders instance variables and event hashes whenever a map is saved.
    if isinstance(data, dict) and isinstance(previous, dict):
        return {
            key: stable_fields(data[key], previous.get(key))
            for key in previous | data
            if key in data
        }
    if isinstance(data, list) and isinstance(previous, list):
        return [stable_fields(a, b) for a, b in zip(data, previous)] + data[len(previous):]
    return data


if __name__ == "__main__":
    files = sorted((ROOT / "50FUCK/Data").glob("*.rxdata"))
    if not files:
        raise SystemExit("No XP data found in 50FUCK/Data")
    for path in files:
        target = ROOT / "Data_Migrated" / (path.stem + ".json")
        data = decode(path)
        previous = json.loads(target.read_text()) if target.exists() else None
        if data != previous:
            write(target, stable_fields(data, previous))
            print(target.name)
    print(f"Exported {len(files)} files")
