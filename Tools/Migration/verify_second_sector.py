"""Check the generated 11–20F maps and the squid's launch sequence against XP."""

import re

from source import ROOT, read, source_map, xp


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
                expected.append(("GlobalFunctions.Scene.AddTimer", (args[0] / 20, False)))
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


def check():
    maps = {v["name"]: int(k) for k, v in xp("MapInfos").items()}
    order = read("Data/Maps/_info.json")["order"]
    locale = (ROOT / "Scripts/Source/Locale/zh_CN.lua").read_text()
    for floor in range(11, 21):
        key = f"Floor{floor:02}"
        assert order[order.index("Floor10") + floor - 10] == key
        game = read(f"Data/Maps/{key}.json")
        original = source_map(maps[f"1:{floor}"])
        w, h = original["width"], original["height"]
        assert game["layerOrder"] == ["floor", "default", "upper"]
        for z, layer in enumerate(game["layerOrder"]):
            rows = game["layers"][layer]["tiles"]
            restored = [0 if i is None else i + 384 for row in rows for i in row[:w]]
            assert restored == original["data"]["data"][z * w * h : (z + 1) * w * h]
        actors = {a["tag"]: a for layer in game["actors"].values() for a in layer}
        assert len(actors) == sum(map(len, game["actors"].values()))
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
                landing_event = number if (floor, tag) == (16, "E01") else str(int(number) + 3)
                marker = original["events"][landing_event]
                assert game["BPClassVarChanged"][tag]["Offset"] == [
                    marker["x"] - event["x"],
                    marker["y"] - event["y"],
                ]
                continue
            graphs = graph_for(actor)["nodeGraph"]
            for j, page in enumerate(event["pages"], 1):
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
                for node in nodes:
                    for p in node["params"]:
                        if isinstance(p, str) and p.startswith("/Game/"):
                            assert (ROOT / p[6:]).is_file(), p
                        for k in re.findall(r"\{(M\d+_E\w+)\}", str(p)):
                            assert f'["{k}"]' in locale, k
        if floor == 15:
            for page_number in range(1, 8):
                check_squid_sequence(actors["E47"], original["events"]["47"], page_number, split=False)
            check_squid_sequence(actors["E69"], original["events"]["69"], 1, split=True)
    print(
        "Verified 11–20F terrain, event placements, stair offsets, dialogue, audio and squid timing."
    )


if __name__ == "__main__":
    check()
