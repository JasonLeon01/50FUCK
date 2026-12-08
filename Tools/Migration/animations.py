"""Split XP animation sheets and produce Ludork visual and sound tracks."""

from source import *
import subprocess
from collections import defaultdict


def media(cmd):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *map(str, cmd)], check=True)


def convert(idx):
    data = xp("Animations")[idx]
    name = "attack" if idx == 1 else f"Tower{idx:02}"
    sheet = next(
        p
        for p in (ROOT / "50FUCK/Graphics/Animations").iterdir()
        if p.stem == data["animation_name"]
    )
    images = ROOT / "Assets/Animations/Tower" / name
    images.mkdir(parents=True, exist_ok=True)
    tracks = defaultdict(list)
    assets = []

    def segment(layer, path, kind, start, end, x=0, y=0, rotation=0, scale=1):
        if path not in assets:
            assets.append(path)

        def at(t):
            return dict(
                time=t, position=[x, y], rotation=rotation, scale=[scale, scale]
            )

        tracks[layer].append(
            dict(
                type=kind,
                asset=assets.index(path),
                startFrame=at(start),
                endFrame=at(end),
            )
        )

    for frame, d in enumerate(data["frames"]):
        n = d["cell_max"]
        cells = d["cell_data"]["data"]
        for layer in range(n):
            pattern, x, y, zoom, rot, mirror, alpha, blend = cells[layer::n][:8]
            if pattern < 0 or alpha == 0:
                continue
            assert not mirror
            file = images / f"{pattern}_{alpha}_{blend}.png"
            if not file.exists() or sheet.suffix.lower() == ".png":
                vf = (
                    f"crop=192:192:{pattern % 5 * 192}:{pattern // 5 * 192},format=rgba"
                )
                if blend == 1 and sheet.suffix.lower() in {".jpg", ".jpeg"}:
                    # Only flattened additive JPGs require a colour key. For RGBA
                    # sheets, colorkey would overwrite the artist's alpha channel.
                    vf += ",colorkey=black:0.01:0.35"
                if alpha != 255:
                    vf += f",colorchannelmixer=aa={alpha / 255}"
                media(["-i", sheet, "-vf", vf, "-frames:v", "1", file])
            segment(
                layer,
                "/Game/" + str(file.relative_to(ROOT)),
                "frame",
                frame / 20,
                (frame + 1) / 20,
                x,
                y,
                -rot,
                zoom / 100,
            )
    for timing in data["timings"]:
        sound = timing["se"]
        if not sound["name"]:
            continue
        src = next(
            p for p in (ROOT / "50FUCK/Audio/SE").iterdir() if p.stem == sound["name"]
        )
        file = (
            ROOT
            / "Assets/Sounds/Tower"
            / f"{src.stem}_{sound['pitch']}_{sound['volume']}.wav"
        )
        file.parent.mkdir(exist_ok=True, parents=True)
        if not file.exists():
            media(
                [
                    "-i",
                    src,
                    "-af",
                    f"aresample=44100,asetrate={441 * sound['pitch']},aresample=44100,volume={sound['volume'] / 100}",
                    "-c:a",
                    "pcm_s16le",
                    file,
                ]
            )
        start = timing["frame"] / 20
        segment(
            len(tracks) + 100,
            "/Game/" + str(file.relative_to(ROOT)),
            "sound",
            start,
            start + 0.05,
        )
    write(
        f"Data/Animations/{name}.json",
        dict(
            name=name,
            frameRate=20,
            assets=assets,
            timeLines=[dict(timeSegments=v) for v in tracks.values()],
            timeTags=[dict(tag="dmg", time=0.1)] if idx == 1 else [],
            type="animation",
        ),
    )
    print(name, len(assets))


for i in (1, 5, 6, 7, 9, 11):
    convert(i)
