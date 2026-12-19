"""Add the H5 Mota entry point to a finished Ludork WebGL package."""

import argparse
import hashlib
from pathlib import Path


RUNTIME = "script.src = assetPath('Main.js');"
ENTRY = """script.dataset.runtime = assetPath('Main.js');
      script.src = 'main.js';"""


def prepare(site: Path) -> None:
    index = site / "index.html"
    html = index.read_text(encoding="utf-8")
    for ext in ("js", "data", "wasm"):
        files = list(site.glob(f"Main.*.{ext}"))
        if len(files) != 1 or not files[0].is_file() or not files[0].stat().st_size:
            raise ValueError(f"Expected one non-empty Main.<hash>.{ext} in {site}")
        with files[0].open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()[:12]
        expected = f"Main.{digest}.{ext}"
        if files[0].name != expected or f'"Main.{ext}":"{expected}"' not in html:
            raise ValueError(f"Invalid WebGL asset or index mapping for {expected}")

    # Only patch the game frame's launch code, after Ludork has hashed its files.
    if html.count(RUNTIME) == 1 and ENTRY not in html:
        html = html.replace(RUNTIME, ENTRY)
    elif html.count(ENTRY) != 1 or RUNTIME in html:
        raise ValueError("Unexpected WebGL loader in index.html. Check the Ludork template.")

    target = site / "main.js"
    loader = Path(__file__).with_name("main.js").read_bytes()
    if target.exists() and target.read_bytes() != loader:
        raise ValueError(f"Refusing to replace an unrelated entry script at {target}")
    target.write_bytes(loader)
    index.write_text(html, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("site", type=Path, help="Directory containing the packaged index.html")
    prepare(parser.parse_args().site)
