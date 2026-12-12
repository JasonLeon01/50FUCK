"""Compare the third sector's playable maps and portal dependency with their XP events."""

import re
from collections import Counter
from struct import unpack
from pathlib import Path

from source import ROOT, read, source_map, xp
from verify_second_sector import check_stair_landings, graph_for

EXPECTED_MAPS = {21: 19, **{floor: floor + 19 for floor in range(22, 31)}, 50: 67}
TRIGGERS = ("action", "touch", "contact", "auto", "parallel")
PAGES = (ROOT / "Scripts/Source/Configs/TowerPages.lua").read_text()


def expected_trigger(floor, event_id, page_number, rm_trigger):
    if floor == 38 and event_id in (12, 13, 14, 15, 16) and page_number == 1:
        assert rm_trigger == 1
        return "contact"
    return TRIGGERS[rm_trigger]


def verify_pages(floor, actor, event, locale):
    profile = actor["bp"].split(".")[-1]
    page_data = re.search(rf"^    {profile} = \{{\n(.*?)^    \}},", PAGES, re.M | re.S)[
        1
    ].splitlines()
    graphs = graph_for(actor)
    assert len(page_data) == len(event["pages"])
    for j, (row, page) in enumerate(zip(page_data, event["pages"]), 1):
        key = (floor, event["id"], j)
        assert f'trigger = "{expected_trigger(*key, page["trigger"])}"' in row, key
        g = page["graphic"]
        if floor == 36:
            assert ("passageTile = true" in row) == (
                g["tile_id"] == 682 and not page["through"]
            ), key
        assert f"opacity = {g['opacity']}" in row, key
        if g["character_name"]:
            file = f"Assets/Characters/Tower/{g['character_name']}.png"
            assert 'texture = "/Game/' + file + '"' in row, key
            w, h = unpack(">II", (ROOT / file).read_bytes()[16:24])
            w //= 4
            h //= 4
            rect = (g["pattern"] * w, (g["direction"] // 2 - 1) * h, w, h)
            assert "rect = { %d, %d, %d, %d }" % rect in row, key
        cond = page["condition"]
        gates = {}
        for name, prefix, val in (
            ("switch1", "S", 1),
            ("switch2", "S", 1),
            ("variable", "V", cond["variable_value"]),
        ):
            if cond[name + "_valid"]:
                gates[prefix + str(cond[name + "_id"])] = val
        if cond["self_switch_valid"]:
            gates[cond["self_switch_ch"]] = 1
        stored = re.search(r"requires = \{([^}]*)\}", row)[1]
        assert {
            k: int(v) for k, v in re.findall(r"(\w+) = (-?\d+)", stored)
        } == gates, key
        cmds = page["list"]
        name = f"onPage{j}"
        graph = graphs["nodeGraph"].get(name, {})
        nodes = graph.get("nodes", [])
        methods = Counter(n["nodeFunction"] for n in nodes)
        if methods["repeatEvent"]:
            body = graphs["nodeGraph"]["onRepeat"]
            assert graphs["startNodes"]["onRepeat"] == 0
            assert body["nodes"][0]["nodeFunction"] == "GlobalFunctions.Scene.AddTimer"
            methods.update(n["nodeFunction"] for n in body["nodes"])
        common = Counter(c["parameters"][0] for c in cmds if c["code"] == 117)
        for code, method in (
            (1, "fight"),
            (4, "openGate"),
            (7, "queueAscent"),
            (11, "collectItem"),
            (22, "rememberPositions"),
        ):
            assert methods[method] == common[code], (key, method)
        assert methods["collectScaledStat"] == common[2] + common[3], key
        assert not any(
            c["code"] in (355, 655) and "$movedevents" in c["parameters"][0]
            for c in cmds
        ), key
        source_routes = [c["parameters"] for c in cmds if c["code"] == 209]
        compiled_routes = [
            n["params"] for n in nodes if n["nodeFunction"] == "startRoute"
        ]
        waits = sum(c["code"] == 210 for c in cmds)
        if key == (32, 36, 4):
            walks = [
                i for i, n in enumerate(nodes) if n["nodeFunction"] == "walkToStair"
            ]
            message = next(
                i
                for i, n in enumerate(nodes)
                if n["nodeFunction"] == "GlobalFunctions.Dialogue.ShowMessageByTag"
            )
            assert [nodes[i]["params"] for i in walks] == [
                ["self", 35, 2, True],
                ["self", 35, 2, False],
            ]
            assert walks[0] < message < walks[1], key
            for i in walks:
                assert [
                    (link["leftOutPin"], link["right"])
                    for link in graph["links"]
                    if link["left"] == i
                ] == [(1, i + 1)], key
            assert compiled_routes == [["self", 35, "pause:4,opacity:0", True]], key
            source_routes = source_routes[
                1:
            ]  # Only the exit's visual tail still uses a forced route.
            waits -= 1
        if floor == 33 and event["id"] == 40 and j in (1, 3, 5):
            expected = {
                1: [(7, 1), (13, 1), (13, 2)],
                3: [(13, 1), (6, 1), (6, 13), (16, 13), (16, 11), (16, 2), (15, 2)],
                5: [(15, 1), (7, 1), (7, 2)],
            }[j]
            walks = [
                i for i, n in enumerate(nodes) if n["nodeFunction"] == "walkThroughTo"
            ]
            assert [nodes[i]["params"] for i in walks] == [
                ["self", 47, x, y] for x, y in expected
            ], key
            for i in walks:
                assert [
                    (link["leftOutPin"], link["right"])
                    for link in graph["links"]
                    if link["left"] == i
                ] == [(1, i + 1)], key
            if j == 5:
                assert compiled_routes == [["self", 47, "pause:4,opacity:0", True]], key
            else:
                waits -= 1 if j == 1 else 2
                source_routes = [
                    (target, r)
                    for target, r in source_routes
                    if r["list"][0]["code"] != 37
                ]
        assert len(compiled_routes) == len(source_routes), key
        for args, (target, route) in zip(compiled_routes, source_routes):
            assert args[1] == target and args[3:] == (
                [True] if route["skippable"] else []
            ), key
        assert methods["waitForRoutes"] == waits, key
        for code, method in (
            (101, "GlobalFunctions.Dialogue.ShowMessageByTag"),
            (102, "GlobalFunctions.Dialogue.ShowSelection"),
        ):
            assert methods[method] == sum(c["code"] == code for c in cmds), key
        sounds = [c["parameters"][0] for c in cmds if c["code"] == 250]
        if common[34]:
            sounds.append(dict(name="attack", volume=80, pitch=100))
            assert any(
                n["params"] == ["self", "HP", -int(event["name"][2:])] for n in nodes
            ), key
        for method, source in [
            ("playSound", sounds),
            ("playMusic", [c["parameters"][0] for c in cmds if c["code"] == 241]),
        ]:
            emitted = [n["params"] for n in nodes if n["nodeFunction"] == method]
            assert len(emitted) == len(source), key
            for params, audio in zip(emitted, source):
                assert Path(params[1]).stem == audio["name"] and params[2:] == [
                    audio["volume"],
                    audio["pitch"] / 100,
                ], key
        for node in nodes:
            for arg in node["params"]:
                if isinstance(arg, str) and arg.startswith("/Game/"):
                    assert (ROOT / arg[6:]).is_file(), arg
                for token in re.findall(r"\{(M\d+_E\w+)\}", str(arg)):
                    assert f'["{token}"]' in locale, token
        if nodes:
            stack = [graphs["startNodes"][name]]
            seen = set()
            while stack:
                i = stack.pop()
                if i not in seen:
                    seen.add(i)
                    stack.extend(
                        link["right"] for link in graph["links"] if link["left"] == i
                    )
            assert seen == set(range(len(nodes))), key


def check():
    check_stair_landings()
    locale = (ROOT / "Scripts/Source/Locale/zh_CN.lua").read_text()
    mapinfos = xp("MapInfos")
    total = 0
    for floor, map_id in EXPECTED_MAPS.items():
        assert mapinfos[str(map_id)]["name"] == f"1:{floor}"
        src = source_map(map_id)
        game = read(f"Data/Maps/Floor{floor:02}.json")
        actors = {a["tag"]: a for entries in game["actors"].values() for a in entries}
        w, h = src["width"], src["height"]
        for z, l in enumerate(game["layerOrder"]):
            layer = game["layers"][l]
            for y in range(h):
                for x in range(w):
                    raw = src["data"]["data"][z * w * h + y * w + x]
                    tile, auto = layer["tiles"][y][x], layer["autoTiles"][y][x]
                    if 0 < raw < 384:
                        assert (
                            96 <= raw < 144
                            and floor == 50
                            and auto == "FinalLava"
                            and tile is None
                        )
                    else:
                        assert (
                            auto is None and (0 if tile is None else tile + 384) == raw
                        )
        # Recursively check common-event dependencies, not just direct CE22 calls.
        common = xp("CommonEvents")
        pending = [
            c["parameters"][0]
            for e in src["events"].values()
            for p in e["pages"]
            for c in p["list"]
            if c["code"] == 117
        ]
        reached = set()
        while pending:
            k = pending.pop()
            if k not in reached:
                reached.add(k)
                pending.extend(
                    c["parameters"][0] for c in common[k]["list"] if c["code"] == 117
                )
        assert 22 not in reached, (floor, "position record policy changed")
        for number, event in src["events"].items():
            tag = f"E{int(number):02}"
            pages = event["pages"]
            if tag not in actors:
                if int(number) in (3, 4, 5):
                    continue
                cmds = [
                    c
                    for p in pages
                    for c in p["list"]
                    if c["code"] not in (0, 108, 408)
                ]
                assert not cmds or [(c["code"], c["parameters"]) for c in cmds] == [
                    (117, [24]),
                    (116, []),
                ], (floor, tag)
                continue
            actor = actors[tag]
            assert actor["position"] == [event["x"], event["y"]], (floor, tag)
            if actor["bp"].startswith("Data.Blueprints.Teleportations."):
                assert tag in ("E01", "E02")
                assert [
                    (c["code"], c["parameters"]) for c in pages[0]["list"] if c["code"]
                ] == [(121, [2, 2, 0 if tag == "E01" else 1]), (117, [7])]
                continue
            verify_pages(floor, actor, event, locale)
        if floor in (21, 22):
            assert actors["E02"]["bp"].endswith(f"F{floor}_E02")
        if floor == 21:
            assert game["BPClassVarChanged"]["E01"] == dict(
                conditionVariable="S131", conditionOperator="==", conditionValue=0
            )
        if floor == 23:
            assert game["BPClassVarChanged"]["E02"] == dict(
                conditionVariable="V214", conditionOperator=">=", conditionValue=13
            )
        if floor == 24:
            command = next(
                c for c in src["events"]["13"]["pages"][0]["list"] if c["code"] == 201
            )
            target = mapinfos[str(command["parameters"][1])]["name"]
            assert target == "1:50" and command["parameters"][2:4] == [12, 8]
            nodes = graph_for(actors["E13"])["nodeGraph"]["onPage1"]["nodes"]
            assert any(
                n["nodeFunction"] == "transferPassage"
                and n["params"][1:4] == ["Floor50", 12, 8]
                for n in nodes
            )
        if floor == 25:
            boss = read(actors["E11"]["bp"].replace(".", "/") + ".json")["attrs"]
            assert boss["defaultOrigin"] == [128, 256] and boss[
                "defaultTranslation"
            ] == [16, 32]
            assert boss["defaultRect"][0][2:] == [256, 256] and actors["E11"][
                "position"
            ] == [12, 7]
        total += len(actors)
        print(f"{floor}F: {len(actors)} actors verified")
    assert len({xp("Tilesets")[i]["tileset_name"] for i in (1, 2)}) == 1
    for attr in ("passages", "priorities", "terrain_tags"):
        assert xp("Tilesets")[1][attr] == xp("Tilesets")[2][attr]
    print(
        f"Verified {total} actors, page gates, stair landings, messages, routes and position-record calls."
    )


if __name__ == "__main__":
    check()
