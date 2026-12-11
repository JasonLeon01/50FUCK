"""Split XP animation sheets and produce Ludork visual and sound tracks."""

from source import *
import subprocess
import wave
from collections import defaultdict


# RGSS updates its animation every other tick of the 40 Hz game loop.
# Keep source boundaries in seconds; the 30 fps timeline samples at alternating 2/1-frame intervals.
XP_FPS = 20
TIMELINE_FPS = 30


def media(cmd):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *map(str, cmd)], check=True)


def hue_shift(degrees):
    """Rotate the RGB hue wheel in sixths, preserving saturation, value and alpha."""
    # The ffmpeg hue filter rotates chroma in YUV, which changes the
    # brightness of saturated sprites. XP instead rotates hue in RGB space.
    prefix = (
        "st(0,r(X,Y));st(1,g(X,Y));st(2,b(X,Y));"
        "st(3,max(ld(0),max(ld(1),ld(2))));"
        "st(4,ld(3)-min(ld(0),min(ld(1),ld(2))));"
        "st(5,if(eq(ld(4),0),0,if(eq(ld(3),ld(0)),(ld(1)-ld(2))/ld(4),"
        "if(eq(ld(3),ld(1)),2+(ld(2)-ld(0))/ld(4),4+(ld(0)-ld(1))/ld(4)))));"
    )

    def channel(offset):
        return (
            prefix + f"st(6,mod(ld(5)+{degrees / 60 + offset + 6},6));"
            "round(ld(3)-ld(4)*clip(min(ld(6),4-ld(6)),0,1))"
        )

    return (
        "format=gbrap,geq="
        + ":".join(
            f"{name}='{channel(offset)}'" for name, offset in zip("rgb", (5, 3, 1))
        )
        + ":a='alpha(X,Y)':interpolation=nearest,format=rgba"
    )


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
    hue = data["animation_hue"] % 360
    additive = False
    rendered = set()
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
            assert not mirror and blend in (0, 1)
            additive |= blend == 1
            file = images / f"{pattern}_{alpha}_{blend}.png"
            if file not in rendered:
                rendered.add(file)
                vf = (
                    f"crop=192:192:{pattern % 5 * 192}:{pattern // 5 * 192},format=rgba"
                )
                # Additive black contributes zero. Keep dark colours intact and
                # preserve the original PNG alpha instead of colour-keying.
                if hue:
                    vf += "," + hue_shift(hue)
                if alpha != 255:
                    vf += f",colorchannelmixer=aa={alpha / 255}"
                media(["-i", sheet, "-vf", vf, "-frames:v", "1", file])
            segment(
                layer,
                "/Game/" + str(file.relative_to(ROOT)),
                "frame",
                frame / XP_FPS,
                (frame + 1) / XP_FPS,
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
        # Measure the converted PCM file: XP pitch changes the sample count.
        with wave.open(str(file), "rb") as audio:
            duration = audio.getnframes() / audio.getframerate()
        start = timing["frame"] / XP_FPS
        sound_track = len(tracks) + 100
        segment(
            sound_track,
            "/Game/" + str(file.relative_to(ROOT)),
            "sound",
            start,
            start + duration,
        )
        tracks[sound_track][-1]["originalDuration"] = duration
    tags = [dict(tag="dmg", time=0.1)] if idx == 1 else []
    if idx in (16, 18, 20, 46):
        for cue in data["timings"]:
            scope = cue["flash_scope"]
            if scope not in (1, 3):
                continue
            duration = cue["flash_duration"]
            tag = f"RMHide:{duration}" if scope == 3 else f"RMTargetFlash:{duration}"
            colour = [
                int(cue["flash_color"][k]) for k in ("red", "green", "blue", "alpha")
            ]
            if scope == 1 and colour != [255] * 4:
                tag += ":" + ":".join(map(str, colour))
            tags.append(dict(tag=tag, time=cue["frame"] / XP_FPS))
    if additive:
        tags.append(dict(tag="RMAdd:" + name, time=0))
    write(
        f"Data/Animations/{name}.json",
        dict(
            name=name,
            frameRate=TIMELINE_FPS,
            assets=assets,
            timeLines=[dict(timeSegments=tracks[layer]) for layer in sorted(tracks)],
            timeTags=tags,
            type="animation",
        ),
    )
    print(name, len(assets))


if __name__ == "__main__":
    for i in (1, 3, 5, 6, 7, 8, 9, 11, 16, 18, 20, 46, 47):
        convert(i)
