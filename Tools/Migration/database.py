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
    enemyDamageHintLevel=1,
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
    "104-03Weapon",
    "104-04Weapon",
    "104-11Shield",
    "104-12Shield",
    "104-13Shield",
    "104-09Shield",
    "104-10Shield",
]:
    asset("Graphics/Icons/" + name + ".png", "Icons/Tower/" + name + ".png")
for name in [
    "section1",
    "section2",
    "section3",
    "section4",
    "section5",
    "boss5",
    "tunak tunak tun",
    "NON-STOP NYAN CAT",
    "啦啦啦",
    "标题",
    "桃花源",
]:
    asset("Audio/BGM/" + name + ".mp3", "Musics/" + name + ".mp3")
asset("Audio/BGM/关羽之歌.ogg", "Musics/关羽之歌.ogg")
for name in [
    "attack",
    "三段式大笑",
    "哈里路亚",
    "公主-我草公主炸啦",
    "公主-桶子爆炸音效",
    "公主-身体不舒服",
    "开始游戏",
    "直接进行一个",
    "002-System02",
    "003-System03",
    "004-System04",
    "door",
    "item",
    "盐铁桶子32F",
    "盐铁桶子32F-1",
    "盐铁桶子32F-2",
    "盐铁桶子32F-3",
    "盐铁桶子32F-3-slow",
    "原版圣经（上）",
    "原版圣经（下）",
    "盐铁桶子狂妄笑声",
    "诶~嘿~你们欺负我~",
    "哎呦我草",
    "盐铁桶子绷不住笑了",
    "这次先饶了你",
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
for source_id, name in ((1, "Tower"), (3, "Tower36")):
    tiles = xp("Tilesets")[source_id]["passages"]["data"][384:]
    write(
        f"Data/Tilesets/{name}.json",
        dict(
            name=name,
            fileName=asset("Graphics/Tilesets/magictower.png", "Tilesets/Tower.png"),
            type="tileset",
            dir4=[[not (p & b) for b in (1, 2, 4, 8)] for p in tiles],
            passable=[p & 15 != 15 for p in tiles],
            materials={},
        ),
    )
# XP's final lava sheet is a strip of four single-cell animation frames.
# Expand each into Ludork's 3x4 autotile layout without smoothing.
src = ROOT / "50FUCK/Graphics/Autotiles/102-CF_Lava02.png"
dst = ROOT / "Assets/Autotiles/FinalLava.png"
filters = [
    f"[0:v]crop=32:32:{32 * i}:0,loop=loop=11:size=1:start=0,tile=3x4[f{i}]"
    for i in range(4)
]
subprocess.run(
    [
        "ffmpeg",
        "-loglevel",
        "error",
        "-y",
        "-i",
        str(src),
        "-filter_complex",
        ";".join([*filters, "[f0][f1][f2][f3]hstack=inputs=4"]),
        "-frames:v",
        "1",
        str(dst),
    ],
    check=True,
)
write(
    "Data/AutoTiles/FinalLava.json",
    dict(
        name="FinalLava",
        fileName="/Game/Assets/Autotiles/FinalLava.png",
        passable=False,
        type="autoTile",
    ),
)
write(
    "Data/Materials/TowerTargetFlash.json",
    dict(
        version=1,
        type="material",
        parameters=[
            dict(
                id="flashAmount", type="float", default=0.0, min=0.0, max=1.0,
                group="Surface",
            ),
            dict(id="flashTint", type="vec3", default=[1, 1, 1], group="Surface"),
        ],
        graph=dict(
            nodes=[
                dict(id="SurfaceInput", type="SurfaceInput", inputs={}, properties={}),
                dict(
                    id="flashTint",
                    type="Parameter",
                    inputs={},
                    properties=dict(id="flashTint"),
                ),
                dict(
                    id="flashAmount",
                    type="Parameter",
                    inputs={},
                    properties=dict(id="flashAmount"),
                ),
                dict(
                    id="flashMix",
                    type="Lerp",
                    inputs=dict(
                        A=dict(node="SurfaceInput", port="BaseColor"),
                        B=dict(node="flashTint", port="Value"),
                        T=dict(node="flashAmount", port="Value"),
                    ),
                    properties={},
                ),
                dict(
                    id="Surface",
                    type="Surface",
                    inputs=dict(BaseColor=dict(node="flashMix", port="Value")),
                    properties={},
                ),
            ],
            output="Surface",
        ),
        rendering=dict(maxVertexOffset=[0.0, 0.0]),
        editor=dict(
            positions=dict(
                SurfaceInput=[0, 0],
                flashTint=[0, 180],
                flashAmount=[0, 360],
                flashMix=[260, 0],
                Surface=[520, 0],
            )
        ),
    ),
)
player = read("Data/General/Player.json")
player["members"]["Bravor"].update(
    HP=1000, ATK=100, DEF=100, MAXHP=1000, animationKey="attack", particleKey=""
)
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
for key in (
    "HalfDefense",
    "ArmorBreak",
    "Multiply",
    "Backstep",
    "Progressive",
    "Chaos",
):
    special_db["members"][key] = dict(
        name="{S_" + key.upper() + "}",
        desc="{S_" + key.upper() + "_DESC}",
        icon="/Game/Assets/Icons/Specials/FixDmg.png",
    )
write("Data/General/Special.json", special_db)
db = read("Data/General/Enemy.json")
for i, key in ENEMIES.items():
    e = xp("Enemies")[i]
    specials = [k for k, r in enumerate(e["element_ranks"]["data"]) if r == 1]
    special_types = {
        4: "Hard",
        5: "First",
        7: "HalfDefense",
        10: "ArmorBreak",
        15: "Retaliation",
        8: "MultiHit",
        9: "Domain",
        17: "Backstep",
        18: "Multiply",
        21: "Progressive",
        24: "Flank",
        25: "Blockade",
        27: "Chaos",
    }
    db["members"][key] = dict(
        name="{MON_%03d}" % i,
        desc="",
        MAXHP=e["maxhp"],
        ATK={38: 1919, 36: 5000}.get(i, e["atk"]),  # common event 17
        DEF=1000 if i == 36 else e["pdef"],
        GOLD=e["gold"],
        EXP=e["exp"],
        special={
            special_types[k]: {
                8: e["eva"],
                9: e["maxsp"],
                17: e["maxsp"],
                18: e["eva"],
                25: e["maxsp"],
            }.get(k, "")
            for k in specials
        },
        drops={},
        animationKey="attack",
        particleKey="",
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
# CE9 deliberately makes item 21 ascend and item 22 descend.
for item, method in (
    ("DownFly", "GoUpstairsSamePos"),
    ("UpFly", "GoDownstairsSamePos"),
):
    db["members"][item]["_graph"]["nodeGraph"]["onUse"]["nodes"][0]["nodeFunction"] = (
        "GlobalFunctions.Mota." + method
    )
for item in ("HolyWater", "Bomb", "YellowMaster"):
    db["members"][item]["usable"] = True
write("Data/General/Item.json", db)
for direction, tile in [("Up", 633), ("Down", 632)]:
    path = f"Data/Blueprints/Teleportations/BP_{direction}stair.json"
    b = read(path)
    texture, rect = graphic({"tile_id": tile})
    b["attrs"].update(texturePath=texture, defaultRect=[rect])
    write(path, b)
