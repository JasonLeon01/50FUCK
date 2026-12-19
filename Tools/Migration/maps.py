from graphs import *
from collections import Counter


def page_info(p, tileset):
    g = p["graphic"]
    tex, rect = graphic(g)
    c = p["condition"]
    gates = {}
    for k in ["switch1", "switch2"]:
        if c[k + "_valid"]:
            gates["S" + str(c[k + "_id"])] = 1
    if c["variable_valid"]:
        gates["V" + str(c["variable_id"])] = c["variable_value"]
    if c["self_switch_valid"]:
        gates[c["self_switch_ch"]] = 1
    info = dict(
        trigger=["action", "touch", "contact", "auto", "parallel"][p["trigger"]],
        requires=gates,
        solid=not p["through"]
        and bool(
            g["character_name"]
            or g["tile_id"]
            and tileset["passages"]["data"][g["tile_id"]]
        ),
        texture=tex,
        rect=rect,
        # Sprite_Character only advances animation frames on character sheets.
        animated=p["step_anime"] and not g["tile_id"],
        opacity=g["opacity"],
    )
    tile = g["tile_id"]
    if tile and not p["through"] and tileset["priorities"]["data"][tile] == 0:
        info["terrainPassable"] = tileset["passages"]["data"][tile] & 15 != 15
    if g["character_hue"]:
        info["hue"] = g["character_hue"]
    if p["move_type"]:
        info.update(
            patrol=route(p["move_route"]["list"]),
            speed=p["move_speed"],
            frequency=p["move_frequency"],
            loop=p["move_route"]["repeat"],
            skip=p["move_route"]["skippable"],
        )
    return info


def lua(x):
    if isinstance(x, dict):
        return "{ " + ", ".join(k + " = " + lua(v) for k, v in x.items()) + " }"
    if isinstance(x, list):
        return "{ " + ", ".join(map(lua, x)) + " }"
    return json.dumps(x, ensure_ascii=False)


definitions = {}
shared = {}
counts = Counter()
unplaced_events = {}


def blueprint(n, e, map_tile):
    tileset = xp("Tilesets")[source_map(n)["tileset_id"]]
    pages = [page_info(p, tileset) for p in e["pages"]]
    if n == 56 and e["id"] in (12, 13, 14, 15, 16):
        # E55 jumps these pickups onto new cells. A landing can initiate collection.
        pages[0]["trigger"] = "contact"
    if (n, e["id"]) == (50, 35):
        # The cutscene revives E35 by tag. Its anonymous wave copies end on this page.
        assert pages[-1]["requires"] == {"A": 1} and not pages[-1]["texture"]
        assert not any(c["code"] for c in e["pages"][-1]["list"])
        pages[-1]["discardWaveCopy"] = True
    if n in FLOORS[11:]:
        for page, original in zip(pages, e["pages"]):
            if original["move_speed"] != 3:
                page["speed"] = original["move_speed"]
            if (
                n in FLOORS[21:]
                and not original["direction_fix"]
                and original["move_type"]
            ):
                page["turnOnMove"] = True
            move_type = original["move_type"]
            if move_type == 3 and n in FLOORS[31:] and page["frequency"] < 6:
                page["moveInterval"] = (
                    (40 - 2 * page["frequency"]) * (6 - page["frequency"]) / 40
                )
            if move_type in (1, 2):
                page.update(
                    patrol="wander" if move_type == 1 else "approach",
                    loop=True,
                    skip=True,
                )
                page["forward"] = {2: "down", 4: "left", 6: "right", 8: "up"}[
                    original["graphic"]["direction"]
                ]
                page["moveInterval"] = (
                    (40 - 2 * page["frequency"]) * (6 - page["frequency"]) / 40
                )
    if e["name"] == "黄门":
        for info in pages:
            info["yellowDoor"] = True
    if n == 54 and any(p["graphic"]["tile_id"] == 682 for p in e["pages"]):
        for info, original in zip(pages, e["pages"]):
            # On tileset 3, an event tile with priority zero supplies the walkable ground.
            info["passageTile"] = (
                original["graphic"]["tile_id"] == 682 and not original["through"]
            )
    if n == 35 and 61 <= e["id"] <= 68:
        pages[0]["decoration"] = True
    if n == 29:
        if e["id"] == 11:
            pages[0]["quickOpen"] = True
        elif e["id"] in (15, 16, 17):
            pages[1]["patrolStartDelay"] = 0.2
    # These three XP tiles form the shop facade. Both shop counters and decoys
    # can use the same tile as the terrain beneath their stationary event.
    facade_tile = map_tile + 384 if map_tile is not None else None
    tile_shop = facade_tile in (635, 636, 637) and all(
        page["graphic"]["tile_id"] == facade_tile and page["move_type"] == 0
        for page in e["pages"]
    )
    if tile_shop:
        for page in pages:
            page.update(texture="", animated=False, interactionOnly=True)
            del page["rect"]
    if e["name"] == "暗墙":
        for info in pages:
            info["breakable"] = True
    monster = re.match(r"怪物(\d+)", e["name"])
    monster_id = int(monster[1]) if monster else None
    if n == 35 and 61 <= e["id"] <= 68:
        monster_id = 41
    elif (n, e["id"]) == (37, 39):
        monster_id = 18
    elif (n, e["id"]) == (67, 6):
        monster_id = 38
        pages[0]["decoration"] = True
    if n in FLOORS[31:] and not monster_id:
        # XP changes event names to enable combat after a disguise is revealed.
        for page in e["pages"]:
            script_text = "".join(
                str(c["parameters"][0]) for c in page["list"] if c["code"] in (355, 655)
            ).replace(chr(92), "")
            form = re.search(
                r'events\[@event_id\]\.event\.name\s*=\s*"怪物(\d+)', script_text
            )
            if form:
                monster_id = int(form[1])
                break
        if n == 56 and 46 <= e["id"] <= 53:
            monster_id = 55
        if (n, e["id"]) == (21, 52):
            monster_id = 30
    enemy = ENEMIES.get(monster_id) if monster_id is not None else None
    assert monster_id is None or enemy
    parent = "TowerEnemy" if enemy else "TowerEvent"
    attrs = dict(tickable=True, collisionEnabled=pages[0]["solid"], tag="")
    if enemy:
        if n in FLOORS[31:]:
            for page, original in zip(pages, e["pages"]):
                if not any(
                    c["code"] == 117 and c["parameters"] == [1]
                    for c in original["list"]
                ):
                    page["decoration"] = True
        for page in pages:
            page["monster"] = monster_id
            if page["trigger"] == "contact" and (n, e["id"]) in {
                (50, 35),
                (25, 41),
                (26, 30),
                (31, 30),
            }:
                page["charge"] = True
                if n == 26:
                    page["monster"] = 12
        attrs.update(ID=enemy, animatable=False)
    if n in (19, 41, 50) and e["id"] == 2:
        parent = "TrialStair"
        attrs.update(
            stairDirection="Up",
            surfaceProperties={"lightBlock": 0.16},
        )
    if (n, e["id"]) == (45, 9):
        attrs["material"] = "Data/Materials/TowerTargetFlash.json"
    graph = dict(nodeGraph={}, startNodes={})
    for i, p in enumerate(e["pages"], 1):
        if n == 2:
            if i != 1:
                continue
            f = Flow()
            for idx, entry in messages(p["list"]):
                f.add(
                    "GlobalFunctions.Dialogue.ShowMessageByTag",
                    "",
                    "{" + prefix(n, 1, 1, idx) + "}",
                    "",
                )
            f.add("GlobalFunctions.Scene.AddTimer", 0.5, False)
            f.add("startCountdown")
        else:
            f = compile_page(n, e, i, p)
        if f.start is not None:
            k = f"onPage{i}"
            graph["nodeGraph"][k] = f.graph()
            graph["startNodes"][k] = f.start
            for event_name, body in f.subgraphs.items():
                assert event_name not in graph["startNodes"]
                graph["nodeGraph"][event_name] = body.graph()
                graph["startNodes"][event_name] = body.start
    if n == 2:
        pages = pages[:1]
    if (
        not tile_shop
        and not graph["nodeGraph"]
        and all(not x["texture"] and not x.get("patrol") for x in pages)
    ):
        return None
    # The editor and the runtime must both start on the active page. Do not
    # borrow a later wall's sprite for a currently empty trigger.
    base = next((page for page in reversed(pages) if not page["requires"]), None)
    if tile_shop:
        attrs.update(tickable=False, animatable=False, texturePath="")
    elif base and base["texture"]:
        attrs.update(texturePath=base["texture"], defaultRect=[base["rect"]])
        _, _, width, height = base["rect"]
        if width > 32 or height > 32:
            attrs.update(
                defaultOrigin=[width // 2, height], defaultTranslation=[16, 32]
            )
        if "hue" in base or ("terrainPassable" in base and base["opacity"] != 255):
            attrs.setdefault("surfaceProperties", {}).update(
                hue=base.get("hue", 0), opacity=base["opacity"] / 255
            )
    else:
        attrs.update(
            texturePath="/Game/Assets/Characters/Tower/Trigger.png",
            defaultRect=[[0, 0, 32, 32]],
            collisionEnabled=False,
        )
    b = dict(
        type="blueprint",
        parent=f"Source.MapActors.{parent}.{parent}",
        attrs=attrs,
        graph=graph,
    )
    sig = json.dumps([b, pages], sort_keys=True)
    if sig not in shared:
        name = "Opening" if n == 2 else f"F{FLOOR_NUMBER[n]:02}_E{e['id']:02}"
        # 7F, 11F, 12F and 14F also use the original F02_E27 explosion.
        # Keep its class stable when the new wall takes over the E27 map tag.
        if (n, e["id"]) == (23, 27):
            name = "F02_E27_Wall"
        elif (n, e["id"]) == (23, 37):
            name = "F02_E27"
        shared[sig] = name
        attrs["profile"] = name
        definitions[name] = pages
        write("Data/Blueprints/Tower/" + name + ".json", b)
    counts["enemy" if enemy else "event"] += 1
    return "Data.Blueprints.Tower." + shared[sig]


def generate(n, name):
    src = source_map(n)
    w = src["width"]
    h = src["height"]
    tiles = src["data"]["data"]
    layers = {}
    actors = {}
    changes = {}
    for i, key in enumerate(["floor", "default", "upper"]):

        def tile(x, y):
            v = tiles[i * w * h + y * w + x]
            if 96 <= v < 144 and n == 67:
                return None
            assert not v or v >= 384
            return v - 384 if v else None

        layers[key] = dict(
            layerName=key,
            layerTileset="Tower36" if src["tileset_id"] == 3 else "Tower",
            tiles=[[tile(x, y) for x in range(w)] + [None] * 4 for y in range(h)],
            actors=[],
            autoTiles=[
                [
                    "FinalLava"
                    if n == 67 and 96 <= tiles[i * w * h + y * w + x] < 144
                    else None
                    for x in range(w)
                ]
                + [None] * 4
                for y in range(h)
            ],
        )
        actors[key] = []
    if src["tileset_id"] == 3:
        # Active XP event tiles outrank the underlying terrain in passability checks.
        layers["passages"] = dict(
            layers["upper"],
            layerName="passages",
            tiles=[[None] * (w + 4) for _ in range(h)],
        )
        actors["passages"] = []
    for eid, e in sorted(src["events"].items(), key=lambda x: int(x[0])):
        k = int(eid)
        tag = f"E{k:02}"
        if n in SIDE_FLOORS and k in (1, 2):
            assert all(c["code"] == 0 for p in e["pages"] for c in p["list"])
            continue
        if n != 2 and k in (1, 2):
            if k == 1 and n == 1:
                continue
            bp = "Data.Blueprints.Teleportations.BP_" + (
                "Upstair" if k == 2 else "Downstair"
            )
            if k == 1 and n == 17:
                bp = "Data.Blueprints.Teleportations.BP_Entrance"
            # The opening turns S34 off after common event 21. Common event 7
            # then resolves the destination stair itself (E01 up, E02 down).
            x, y = e["x"], e["y"]
            assert all(
                layer["tiles"][y][x] in (None, 11, 298) for layer in layers.values()
            )
            assert not any(
                other["id"] > 5 and (other["x"], other["y"]) == (x, y)
                for other in src["events"].values()
            )
            if k == 2 and n == 31:
                changes[tag] = dict(
                    conditionVariable="V158", conditionOperator=">=", conditionValue=16
                )
            if k == 2 and n == 38:
                changes[tag] = dict(
                    conditionVariable="DanceStairsHidden",
                    conditionOperator="==",
                    conditionValue=0,
                )
            if k == 1 and n == 19:
                changes[tag] = dict(
                    conditionVariable="S131", conditionOperator="==", conditionValue=0
                )
            if k == 2 and n == 42:
                changes[tag] = dict(
                    conditionVariable="V214", conditionOperator=">=", conditionValue=13
                )
            if k == 2 and n in (19, 41, 50):
                bp = blueprint(n, e, None)
            if (n, k) == (58, 2):
                changes[tag] = dict(
                    conditionVariable="V187", conditionOperator=">=", conditionValue=4
                )
            if (n, k) in ((60, 2), (62, 1)):
                changes[tag] = dict(floorStepDistance=2)
            if (n, k) == (66, 2):
                bp = blueprint(n, e, None)
            counts["stairs"] += 1
        elif (
            k in (3, 4, 5)
            or len(e["pages"]) == 1
            and [
                (c["code"], c["parameters"])
                for c in e["pages"][0]["list"]
                if c["code"] not in (0, 108, 408)
            ]
            == [(117, [24]), (116, [])]
        ):
            continue
        else:
            bp = blueprint(n, e, layers["default"]["tiles"][e["y"]][e["x"]])
        if bp:
            # Draw every XP event above the terrain, including controllers with later visible pages.
            layer = next(reversed(layers))
            actors[layer].append(dict(tag=tag, bp=bp, position=[e["x"], e["y"]]))
    # XP's copy routines inspect all events, including hidden stair markers and erased BGM controllers.
    placed = {actor["tag"] for entries in actors.values() for actor in entries}
    unplaced_events[name] = {
        f"E{e['id']:02}": [e["x"], e["y"]]
        for e in sorted(src["events"].values(), key=lambda e: e["id"])
        if f"E{e['id']:02}" not in placed and 6 <= e["x"] <= 18 and 1 <= e["y"] <= 13
    }
    write(
        f"Data/Maps/{name}.json",
        dict(
            mapName="{TOWER_OPEN}" if n == 2 else "{TOWER_%02d}" % FLOOR_NUMBER[n],
            width=w + 4,
            height=h,
            layerOrder=list(layers),
            layers=layers,
            ambientLight=[255, 255, 255, 255],
            actors=actors,
            bgm=(
                "/Game/Assets/Musics/section5.mp3"
                if 41 <= FLOOR_NUMBER[n] <= 49
                else "/Game/Assets/Musics/section4.mp3"
                if 31 <= FLOOR_NUMBER[n] <= 40
                else "/Game/Assets/Musics/section3.mp3"
                if FLOOR_NUMBER[n] >= 21
                else "/Game/Assets/Musics/section2.mp3"
                if FLOOR_NUMBER[n] >= 11
                else "/Game/Assets/Musics/section1.mp3"
            )
            if n not in (1, 2)
            else "",
            bgmFilter=dict(volume=80, pitch=1.0) if n not in (1, 2) else {},
            bgs="",
            bgsFilter={},
            panorama="" if n == 2 else "/Game/Assets/Panoramas/Tower.png",
            fog=dict(
                enabled=False,
                colour=[255] * 4,
                density=0.5,
                scale=256,
                velocity=[15, 15],
                turbulence=0.5,
                seed=0,
            ),
            **({"BPClassVarChanged": changes} if n != 44 or changes else {}),
            type="map",
        ),
    )


if __name__ == "__main__":
    entrance = read("Data/Blueprints/Teleportations/BP_Downstair.json")
    entrance["attrs"].pop("texturePath")
    entrance["attrs"].pop("defaultRect")
    entrance["graph"] = dict(nodeGraph={}, startNodes={})
    write("Data/Blueprints/Teleportations/BP_Entrance.json", entrance)
    keys = [f"Floor{x:02}" for x in range(len(FLOORS))]
    generate(2, "Opening")
    for n, name in zip(FLOORS, keys):
        generate(n, name)
    side_keys = []
    for n, floor in SIDE_FLOORS.items():
        name = f"Floor{floor:02}"
        generate(n, name)
        side_keys.append(name)
    write("Data/Maps/_info.json", dict(order=["Opening", *keys, *side_keys]))
    (ROOT / "Scripts/Source/Configs/TowerUnplacedEvents.lua").write_text(
        "-- Generated by Tools/Migration/maps.py for XP event-copy occupancy checks.\nreturn {\n"
        + "".join(
            f"    {name} = {lua(events)},\n"
            for name, events in unplaced_events.items()
            if events
        )
        + "}\n"
    )
    (ROOT / "Scripts/Source/Configs/RegionDict.lua").write_text(
        "return { Mota = " + lua(keys) + ", Finale = " + lua(side_keys) + " }\n"
    )
    (ROOT / "Scripts/Source/Configs/TowerPages.lua").write_text(
        "-- Generated by Tools/Migration/maps.py from map page conditions and sprite data.\nreturn {\n"
        + "".join(
            "    "
            + name
            + " = {\n"
            + "".join("        " + lua(p) + ",\n" for p in pages)
            + "    },\n"
            for name, pages in definitions.items()
        )
        + "}\n"
    )
    print(counts, len(definitions), "blueprints")
