"""Compare the last two sectors with XP, including the conditional and skipped stairs."""

from collections import Counter
import re
from source import FLOOR_NUMBER, ROOT, read, source_map, xp
from verify_second_sector import check_stair_landings, graph_for
from verify_third_sector import PAGES, expected_trigger, verify_pages


def check_touch_triggers():
    profiles = {
        name: body.splitlines()
        for name, body in re.findall(
            r"^    (\w+) = \{\n(.*?)^    \},", PAGES, re.M | re.S
        )
    }
    counts = Counter()
    for map_id, floor in FLOOR_NUMBER.items():
        game = read(f"Data/Maps/Floor{floor:02}.json")
        actors = {a["tag"]: a for layer in game["actors"].values() for a in layer}
        for event in source_map(map_id)["events"].values():
            for i, page in enumerate(event["pages"]):
                trigger = page["trigger"]
                if trigger not in (1, 2) or not any(
                    c["code"] not in (0, 108, 408) for c in page["list"]
                ):
                    continue
                actor = actors[f"E{event['id']:02}"]
                profile = actor["bp"].split(".")[-1]
                effective = expected_trigger(floor, event["id"], i + 1, trigger)
                if profile in profiles:
                    assert f'trigger = "{effective}"' in profiles[profile][i], (
                        floor,
                        event["id"],
                        i + 1,
                    )
                else:
                    assert event["id"] in (1, 2) and trigger == 1
                    assert graph_for(actor)["startNodes"]["onOverlap"] is not None
                counts[effective] += 1
    print(
        f"Verified {counts['touch']} player-touch and {counts['contact']} event-touch pages."
    )


def check():
    check_touch_triggers()
    check_stair_landings()
    locale = (ROOT / "Scripts/Source/Locale/zh_CN.lua").read_text()
    unplaced = dict(
        re.findall(
            r"^    (\w+) = (.+),$",
            (ROOT / "Scripts/Source/Configs/TowerUnplacedEvents.lua").read_text(),
            re.M,
        )
    )
    maps = {v["name"]: int(k) for k, v in xp("MapInfos").items()}
    totals = Counter()
    for name in read("Data/Maps/_info.json")["order"]:
        game = read(f"Data/Maps/{name}.json")
        top = game["layerOrder"][-1]
        assert all(
            not rows for layer, rows in game["actors"].items() if layer != top
        ), name
        # These XP shop tiles also carry collision or dialogue, including the 32F trap.
        for tag in {
            "Floor04": ("E36",),
            "Floor12": ("E46", "E79"),
            "Floor32": ("E45",),
        }.get(name, ()):
            actor = next(a for a in game["actors"][top] if a["tag"] == tag)
            attrs = read(actor["bp"].replace(".", "/") + ".json")["attrs"]
            assert (
                attrs["texturePath"] == ""
                and not attrs["animatable"]
                and attrs["collisionEnabled"]
            ), (name, tag)
        if name == "Opening" or not 31 <= (floor := int(name[5:])) <= 49:
            continue
        src = source_map(maps[f"1:{floor}"])
        w, h = src["width"], src["height"]
        if floor == 36:
            tileset = read("Data/Tilesets/Tower36.json")
            passages = xp("Tilesets")[src["tileset_id"]]["passages"]["data"][384:]
            assert all(
                layer["layerTileset"] == "Tower36" for layer in game["layers"].values()
            )
            assert tileset["passable"] == [p & 15 != 15 for p in passages]
            assert tileset["dir4"] == [
                [not p & bit for bit in (1, 2, 4, 8)] for p in passages
            ]
            assert top == "passages" and all(
                t is None for row in game["layers"][top]["tiles"] for t in row
            )
        for z, layer in enumerate(("floor", "default", "upper")):
            tiles = game["layers"][layer]["tiles"]
            assert [
                (v + 384 if v is not None else 0) for row in tiles for v in row[:w]
            ] == src["data"]["data"][z * w * h : (z + 1) * w * h], name
        actors = {int(a["tag"][1:]): a for a in game["actors"][top]}
        assert len(actors) == len(game["actors"][top])
        assert {
            int(eid): (int(x), int(y))
            for eid, x, y in re.findall(
                r"E(\d+) = \{ (\d+), (\d+) \}", unplaced.get(name, "")
            )
        } == {
            e["id"]: (e["x"], e["y"])
            for e in src["events"].values()
            if e["id"] not in actors and 6 <= e["x"] <= 18 and 1 <= e["y"] <= 13
        }, name
        if floor == 35:
            triggers = {
                (eid, page)
                for eid, actor in actors.items()
                for page, graph in graph_for(actor)["nodeGraph"].items()
                if any(
                    n["nodeFunction"] == "setFlag"
                    and n["params"] == ["self", "S145", 1]
                    for n in graph["nodes"]
                )
            }
            assert triggers == {(9, "onPage1")} | {
                (eid, "onPage2") for eid in (20, 23, 29, 60)
            }
        for event in src["events"].values():
            eid = event["id"]
            pages = event["pages"]
            cmds = [
                c for p in pages for c in p["list"] if c["code"] not in (0, 108, 408)
            ]
            if eid not in actors:
                assert (
                    eid in (3, 4, 5)
                    or not cmds
                    or [(c["code"], c["parameters"]) for c in cmds]
                    == [(117, [24]), (116, [])]
                ), (floor, eid)
                continue
            a = actors[eid]
            assert a["position"] == [event["x"], event["y"]]
            if a["bp"].startswith("Data.Blueprints.Teleportations."):
                assert eid in (1, 2) and any(
                    c["code"] == 117 and c["parameters"] == [7] for c in cmds
                )
                jump = sum(c["code"] == 122 and c["parameters"][0] == 2 for c in cmds)
                assert (
                    game.get("BPClassVarChanged", {})
                    .get(a["tag"], {})
                    .get("floorStepDistance", 1)
                    == 1 + jump
                )
            else:
                verify_pages(floor, a, event, locale)
            totals["pages"] += len(pages)
            totals["actors"] += 1
        print(f"{floor}F: {len(actors)} actors")
    print(f"{totals['actors']} actors, {totals['pages']} pages verified")


if __name__ == "__main__":
    check()
