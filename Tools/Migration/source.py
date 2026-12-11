"""Read XP data offline. Runtime uses only native Ludork assets."""

from pathlib import Path
import json, shutil, re
from functools import lru_cache

ROOT = Path(__file__).resolve().parents[2]


def read(file):
    return json.loads((ROOT / file).read_text())


def write(file, value):
    path = ROOT / file
    path.parent.mkdir(exist_ok=True, parents=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


@lru_cache(None)
def xp(name):
    return read("Data_Migrated/" + name + ".json")


def source_map(i):
    return xp(f"Map{i:03}")


FLOORS = [
    1,
    17,
    *range(23, 32),
    18,
    *range(32, 41),
    19,
    *range(41, 50),
    20,
    *range(50, 59),
    21,
    *range(59, 67),
]
# 24F's one-way passage has a real destination outside the contiguous stair chain.
SIDE_FLOORS = {67: 50}
FLOOR_NUMBER = {**dict(zip(FLOORS, range(len(FLOORS)))), **SIDE_FLOORS}

ITEMS = {
    1: "KEY_Y",
    2: "KEY_B",
    3: "KEY_R",
    4: "EnemyBook",
    5: "DialogueBook",
    6: "BreakLava",
    8: "ClearWall",
    9: "BreakWall",
    12: "Teleport",
    13: "CentreFly",
    16: "YellowMaster",
    19: "Bomb",
    20: "UnluckyCoin",
    21: "DownFly",
    22: "UpFly",
    49: "Cross",
    50: "Dagger",
    51: "HolyWater",
    52: "EggKey",
}
ENEMIES = {
    3: "Slime",
    4: "RedSlime",
    8: "Bat",
    12: "Skeleton",
    13: "SkeletonSoldier",
    14: "Captain",
    16: "Mage",
    20: "Guard",
    21: "SeniorGuard",
    5: "BigSlime",
    6: "CounterSlime",
    9: "BigBat",
    11: "SilverBucket",
    17: "SeniorMage",
    18: "Orc",
    19: "OrcWarrior",
    23: "StoneEgg",
    32: "Squid",
    41: "SquidArm",
    7: "SlimeKing",
    35: "TitaniumBucket",
    38: "FinalBucket",
    10: "DomainBat",
    15: "SiliconWarrior",
    22: "EliteGuard",
    24: "Warrior",
    25: "FourHitKnight",
    26: "KnightCaptain",
    27: "DarkKnight",
    28: "Swordsman",
    29: "JuniorBucket",
    30: "EliteBucket",
    31: "BlockadeBucket",
    33: "Dragon",
    34: "MagicGuard",
    36: "GoldBucket",
    37: "DemonKing",
    52: "EarthCaptain",
    53: "WallCaptain",
    54: "EggCaptain",
    55: "ShieldCaptain",
    56: "HorseCaptain",
    57: "BucketCaptain",
    58: "MountedCaptain",
    61: "IronBat",
    62: "SurpriseGuard",
}


def asset(src, dst):
    src = ROOT / "50FUCK" / src
    if not src.exists():
        src = next(
            p for p in src.parent.iterdir() if p.name.lower() == src.name.lower()
        )
    path = ROOT / "Assets" / dst
    if path.exists() and path.read_bytes() == src.read_bytes():
        return "/Game/Assets/" + dst
    path.parent.mkdir(exist_ok=True, parents=True)
    shutil.copyfile(src, path)
    return "/Game/Assets/" + dst


def graphic(g):
    if g["tile_id"]:
        i = g["tile_id"] - 384
        return "/Game/Assets/Tilesets/Tower.png", [32 * (i % 8), 32 * (i // 8), 32, 32]
    name = g["character_name"]
    if not name:
        return "", [0, 0, 32, 32]
    from struct import unpack

    file = "Characters/Tower/" + name + ".png"
    path = asset("Graphics/Characters/" + name + ".png", file)
    w, h = unpack(">II", (ROOT / "Assets" / file).read_bytes()[16:24])
    w //= 4
    h //= 4
    return path, [g["pattern"] * w, (g["direction"] // 2 - 1) * h, w, h]
