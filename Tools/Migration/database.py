from source import *
from copy import deepcopy
import subprocess


def config(name, **updates):
    file = "Data/Configs/" + name + ".json"
    data = read(file)
    for k, v in updates.items():
        data[k]["value"] = v
    write(file, data)


config(
    "System",
    gameSize=[768, 480],
    title="50FUCK",
    startMap="Opening.json",
    startPos=[9, 5],
    titleBackgroundFile=asset("Graphics/Titles/bg1.png", "System/TowerTitle.png"),
)
config(
    "Gameplay",
    enemyDefeatShatterEffectEnabled=False,
    hideDisconnectedRegions=False,
    enemyDamageHintLevel=2,
)
asset("Graphics/Panoramas/statusBackgroundEmpty.png", "Panoramas/Tower.png")
# A transparent 32x32 texture keeps touch-only actors exactly one cell wide.
subprocess.run(
    [
        "ffmpeg",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "lavfi",
        "-i",
        "color=c=black@0:s=32x32,format=rgba",
        "-frames:v",
        "1",
        str(ROOT / "Assets/Characters/Tower/Trigger.png"),
    ],
    check=True,
)
for name in ["statusBackground", "statusKeys"]:
    asset("Graphics/Titles/" + name + ".png", "System/" + name + ".png")
for name in [
    "104-01Weapon",
    "104-02Weapon",
    "104-05Weapon",
    "104-09Shield",
    "104-10Shield",
]:
    asset("Graphics/Icons/" + name + ".png", "Icons/Tower/" + name + ".png")
for name in ["section1", "section2", "啦啦啦", "标题", "桃花源"]:
    asset("Audio/BGM/" + name + ".mp3", "Musics/" + name + ".mp3")
for name in [
    "开始游戏",
    "直接进行一个",
    "002-System02",
    "003-System03",
    "004-System04",
    "door",
    "item",
    "3F",
    "10F",
    "20F",
    "229di_atse1",
    "不",
    "盐铁桶子狂妄の笑声",
    "Pikaqiu！",
    "zone",
    "盐铁桶子冷笑",
    "桶子的笑声 (1)",
]:
    src = next(p for p in (ROOT / "50FUCK/Audio/SE").iterdir() if p.stem == name)
    subprocess.run(
        [
            "ffmpeg",
            "-loglevel",
            "error",
            "-y",
            "-i",
            str(src),
            "-c:a",
            "pcm_s16le",
            str(ROOT / "Assets/Sounds" / (name + ".wav")),
        ],
        check=True,
    )
config(
    "Audio",
    titleBGM="/Game/Assets/Musics/标题.mp3",
    getSE="/Game/Assets/Sounds/item.wav",
    gateSE="/Game/Assets/Sounds/door.wav",
)
tiles = xp("Tilesets")[1]["passages"]["data"][384:]
write(
    "Data/Tilesets/Tower.json",
    dict(
        name="Tower",
        fileName=asset("Graphics/Tilesets/magictower.png", "Tilesets/Tower.png"),
        type="tileset",
        dir4=[[not (p & b) for b in (1, 2, 4, 8)] for p in tiles],
        passable=[p != 15 for p in tiles],
        materials={},
    ),
)
player = read("Data/General/Player.json")
player["members"]["Bravor"].update(HP=1000, ATK=100, DEF=100, MAXHP=1000)
write("Data/General/Player.json", player)
bp = read("Data/Blueprints/Players/BP_Bravor.json")
bp["attrs"]["texturePath"] = asset(
    "Graphics/Characters/011-Braver01.png", "Characters/Tower/011-Braver01.png"
)
# XP has one fully transparent spacer row after each 32px direction.
# It must not enlarge the Ludork collision footprint.
subprocess.run(
    [
        "ffmpeg",
        "-loglevel",
        "error",
        "-y",
        "-i",
        str(ROOT / "50FUCK/Graphics/Characters/011-Braver01.png"),
        "-filter_complex",
        "split=4[a][b][c][d];[a]crop=128:32:0:0[a0];[b]crop=128:32:0:33[b0];[c]crop=128:32:0:66[c0];[d]crop=128:32:0:99[d0];[a0][b0][c0][d0]vstack=inputs=4",
        "-frames:v",
        "1",
        str(ROOT / "Assets/Characters/Tower/011-Braver01.png"),
    ],
    check=True,
)
bp["attrs"].pop("lightComp", None)
bp["attrs"]["speed"] = round(10 * 2**5.1)
write("Data/Blueprints/Players/BP_Bravor.json", bp)
special_db = read("Data/General/Special.json")
special_db["members"]["Retaliation"] = dict(
    name="{S_RETALIATION}",
    desc="{S_RETALIATION_DESC}",
    icon="/Game/Assets/Icons/Specials/FixDmg.png",
)
write("Data/General/Special.json", special_db)
db = read("Data/General/Enemy.json")
for i, key in ENEMIES.items():
    e = xp("Enemies")[i]
    specials = [k for k, r in enumerate(e["element_ranks"]["data"]) if r == 1]
    special_types = {4: "Hard", 5: "First", 15: "Retaliation"}
    db["members"][key] = dict(
        name="{MON_%03d}" % i,
        desc="",
        MAXHP=e["maxhp"],
        ATK=e["atk"],
        DEF=e["pdef"],
        GOLD=e["gold"],
        EXP=e["exp"],
        special={special_types[k]: "" for k in specials},
        drops={},
        ANIMATION_KEY="attack",
    )
write("Data/General/Enemy.json", db)
db = read("Data/General/Item.json")
for i, key in ITEMS.items():
    item = xp("Items")[i]
    row = db["members"].setdefault(key, deepcopy(db["members"]["KEY_Y"]))
    row.update(
        name="{ITEM_%03d}" % i,
        desc="{ITEM_%03d_DESC}" % i,
        price=item["price"],
        icon=asset(
            "Graphics/Icons/" + item["icon_name"] + ".png", f"Icons/Tower/{i:03}.png"
        ),
    )
db["members"]["HolyWater"]["usable"] = True
write("Data/General/Item.json", db)
for direction, tile in [("Up", 633), ("Down", 632)]:
    path = f"Data/Blueprints/Teleportations/BP_{direction}stair.json"
    b = read(path)
    texture, rect = graphic({"tile_id": tile})
    b["attrs"].update(texturePath=texture, defaultRect=[rect])
    write(path, b)
