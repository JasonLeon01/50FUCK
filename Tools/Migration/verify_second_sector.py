"""Verify stair arrivals across the tower and the generated 1–20F maps against XP."""

import re

from source import FLOORS, ROOT, read, source_map, xp


def graph_for(actor):
    return read(actor["bp"].replace(".", "/") + ".json")["graph"]


def check_squid_sequence(actor, event, page_number, *, split):
    # Compare actual execution order, including the delay before the next cycle.
    expected = []
    frame = 0
    for command in event["pages"][page_number - 1]["list"]:
        args = command["parameters"]
        if command["code"] == 106:
            frame += 2 * args[0]
            if split:
                expected.append(("waitUntilFrame", frame))
            else:
                expected.append(
                    ("GlobalFunctions.Scene.AddTimer", (args[0] / 20, False))
                )
        elif command["code"] == 250:
            expected.append(("playSound", args[0]["name"]))
        elif command["code"] == 355:
            match = re.fullmatch(r"event_jump_to_you\((\d+)\)", args[0])
            expected.append(("jumpToPlayer", int(match[1])))
        elif command["code"] == 117:
            assert args == [22]
            expected.append(("rememberPositions", None))
        else:
            assert command["code"] == 0
    graph = graph_for(actor)
    page_key = f"onPage{page_number}"
    page = graph["nodeGraph"][page_key]
    next_node = {link["left"]: link["right"] for link in page["links"]}
    actual = []
    i = graph["startNodes"][page_key]
    while i is not None:
        assert len(actual) < len(page["nodes"])
        node = page["nodes"][i]
        method = node["nodeFunction"]
        arg = node["params"][1] if len(node["params"]) > 1 else None
        if method == "GlobalFunctions.Scene.AddTimer":
            arg = tuple(node["params"])
        elif method == "playSound":
            arg = arg.rsplit("/", 1)[-1].removesuffix(".wav")
        actual.append((method, arg))
        i = next_node.get(i)
    assert actual == expected and len(actual) == len(page["nodes"])


def check_stair_landings():
    # Trace S34 through the opening before checking the actual arrival coordinates.
    def switch34(commands):
        return [
            c["parameters"][2] == 0
            for c in commands
            if c["code"] == 121 and c["parameters"][0] <= 34 <= c["parameters"][1]
        ]

    common = xp("CommonEvents")
    init = common[21]["list"]
    assert all(
        True not in switch34(event["list"])
        for event in common
        if event and event["id"] != 21
    )
    opening = source_map(2)["events"]["1"]["pages"][2]["list"]
    call = next(
        i for i, c in enumerate(opening) if c["code"] == 117 and c["parameters"] == [21]
    )
    transfer = next(i for i, c in enumerate(opening) if c["code"] == 201)
    assert (
        call < transfer
        and switch34(init)[-1]
        and switch34(opening[call:transfer])[-1] is False
    )
    assert read("Data/Blueprints/Teleportations/BP_Upstair.json")["attrs"].get(
        "Offset", [0, 0]
    ) == [0, 0]
    assert read("Data/Blueprints/Teleportations/BP_Downstair.json")["attrs"].get(
        "Offset", [0, 0]
    ) == [0, 0]
    for floor, map_id in enumerate(FLOORS):
        original = source_map(map_id)["events"]
        game = read(f"Data/Maps/Floor{floor:02}.json")
        actors = {a["tag"]: a for layer in game["actors"].values() for a in layer}
        for event in original.values():
            for page in event["pages"]:
                commands = page["list"]
                assert True not in switch34(commands), (
                    floor,
                    event["id"],
                    "S34 enabled",
                )
                assert not any(
                    c["code"] == 117 and c["parameters"] == [21] for c in commands
                )
        for number in (1, 2):
            tag = f"E{number:02}"
            if floor == 0 and number == 1:
                assert tag not in actors
                continue
            event = original[str(number)]
            x, y = actors[tag]["position"]
            dx, dy = game.get("BPClassVarChanged", {}).get(tag, {}).get("Offset", [0, 0])
            assert [x + dx, y + dy] == [event["x"], event["y"]], (floor, tag)


def check():
    check_stair_landings()
    maps = {v["name"]: int(k) for k, v in xp("MapInfos").items()}
    order = read("Data/Maps/_info.json")["order"]
    locale = (ROOT / "Scripts/Source/Locale/zh_CN.lua").read_text()
    profiles = dict(re.findall(
        r"^    (\w+) = \{\n(.*?)^    \},",
        (ROOT / "Scripts/Source/Configs/TowerPages.lua").read_text(),
        re.M | re.S,
    ))
    for floor in range(1, 21):
        key = f"Floor{floor:02}"
        assert order[order.index("Floor10") + floor - 10] == key
        game = read(f"Data/Maps/{key}.json")
        original = source_map(maps[f"1:{floor}"])
        w, h = original["width"], original["height"]
        tileset = xp("Tilesets")[original["tileset_id"]]
        assert game["layerOrder"] == ["floor", "default", "upper"]
        for z, layer in enumerate(game["layerOrder"]):
            rows = game["layers"][layer]["tiles"]
            restored = [0 if i is None else i + 384 for row in rows for i in row[:w]]
            assert restored == original["data"]["data"][z * w * h : (z + 1) * w * h]
        actors = {a["tag"]: a for layer in game["actors"].values() for a in layer}
        assert len(actors) == sum(map(len, game["actors"].values()))
        assert set(actors) <= {f"E{int(n):02}" for n in original["events"]}, key
        for number, event in original["events"].items():
            tag = f"E{int(number):02}"
            if tag not in actors:
                if int(number) in (3, 4, 5):
                    continue
                commands = [
                    c
                    for p in event["pages"]
                    for c in p["list"]
                    if c["code"] not in (0, 108, 408)
                ]
                if [(c["code"], c["parameters"]) for c in commands] == [
                    (117, [24]),
                    (116, []),
                ]:
                    continue
                assert not commands and not any(
                    p["graphic"]["character_name"] or p["graphic"]["tile_id"]
                    for p in event["pages"]
                ), (key, tag)
                continue
            actor = actors[tag]
            assert actor["position"] == [event["x"], event["y"]]
            if int(number) in (1, 2):
                continue
            graphs = graph_for(actor)["nodeGraph"]
            rows = profiles[actor["bp"].split(".")[-1]].splitlines()
            assert len(rows) == len(event["pages"]), (key, tag)
            for j, page in enumerate(event["pages"], 1):
                row = rows[j - 1]
                graphic = page["graphic"]
                trigger = ("action", "touch", "contact", "auto", "parallel")[page["trigger"]]
                assert f'trigger = "{trigger}"' in row, (key, tag, j)
                assert re.search(rf'opacity = {graphic["opacity"]}\b', row), (key, tag, j)
                # A fully transparent event tile can still block and trigger on bump.
                tile = graphic["tile_id"]
                if tile:
                    passage = tileset["passages"]["data"][tile]
                    solid = not page["through"] and bool(passage)
                    assert ("solid = true" in row) == solid, (key, tag, j)
                    if not page["through"] and tileset["priorities"]["data"][tile] == 0:
                        passable = str(passage & 15 != 15).lower()
                        assert f"terrainPassable = {passable}" in row, (key, tag, j)
                nodes = graphs.get(f"onPage{j}", {}).get("nodes", [])
                for code, method in (
                    (101, "ShowMessageByTag"),
                    (102, "ShowSelection"),
                    (250, "playSound"),
                    (241, "playMusic"),
                ):
                    assert sum(c["code"] == code for c in page["list"]) == sum(
                        node["nodeFunction"].split(".")[-1] == method for node in nodes
                    ), (key, tag, j, code)
                if floor <= 10:
                    lightning = [
                        c["parameters"][0] == 31
                        for c in page["list"]
                        if c["code"] == 117 and c["parameters"] in ([31], [32])
                    ]
                    assert lightning == [
                        node["params"][1] for node in nodes
                        if node["nodeFunction"] == "lightning"
                    ], (key, tag, j)
                    assert sum(
                        c["code"] == 355 and c["parameters"][0].startswith("c4(")
                        for c in page["list"]
                    ) == sum(node["nodeFunction"] == "explode" for node in nodes), (key, tag, j)
                for node in nodes:
                    for p in node["params"]:
                        if isinstance(p, str) and p.startswith("/Game/"):
                            assert (ROOT / p[6:]).is_file(), p
                        for k in re.findall(r"\{(M\d+_E\w+)\}", str(p)):
                            assert f'["{k}"]' in locale, k
        if floor == 15:
            for page_number in range(1, 8):
                check_squid_sequence(
                    actors["E47"], original["events"]["47"], page_number, split=False
                )
            check_squid_sequence(actors["E69"], original["events"]["69"], 1, split=True)
    print(
        f"Verified 0–{len(FLOORS)-1}F stair arrivals and 1–20F terrain, events, tile collisions, dialogue, audio and squid timing."
    )


if __name__ == "__main__":
    check()
