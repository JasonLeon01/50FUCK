"""Compile XP editor commands to editable Ludork graph nodes and execution links."""

from source import *
from text import messages, prefix


class Flow:
    def __init__(self):
        self.nodes = []
        self.links = []
        self.tails = []
        self.start = None
        self.row = 0
        self.col = 0

    def add(self, name, *args):
        idx = len(self.nodes)
        params = list(args) if name.startswith("GlobalFunctions.") else ["self", *args]
        self.nodes.append(
            dict(nodeFunction=name, params=params, pos=[self.col * 520, self.row * 320])
        )
        self.col += 1
        if self.start is None:
            self.start = idx
        for source, pin in self.tails:
            self.links.append(
                dict(
                    left=source,
                    right=idx,
                    leftOutPin=pin,
                    rightInPin=0,
                    linkType="Exec",
                )
            )
        self.tails = [(idx, 0)]
        return idx

    def graph(self):
        return dict(nodes=self.nodes, links=self.links)


def route(commands):
    out = []
    for x in commands:
        c = x["code"]
        a = x["parameters"]
        if c in (0, 35, 36, 29):
            continue
        label = {
            1: "down",
            2: "left",
            3: "right",
            4: "up",
            5: "downLeft",
            6: "downRight",
            7: "upLeft",
            8: "upRight",
            9: "random",
            10: "chase",
            11: "flee",
            14: "jump",
            15: "pause",
            16: "faceDown",
            17: "faceLeft",
            18: "faceRight",
            19: "faceUp",
            37: "through",
            38: "solid",
            42: "opacity",
        }[c]
        out.append(":".join(map(str, [label, *a])))
    return ",".join(out)


def script(add, s):
    if s.startswith("c4("):
        args = list(map(int, re.findall(r"\d+", s[3:])))
        add("explode", args[0], args[1] if len(args) > 1 else 6)
    elif s.startswith("@addhp"):
        amount = int(re.search(r"@addhp\s*=\s*(-?\d+)", s)[1])
        add("changeStat", "HP", -amount)
    elif s.startswith("do_boom_event"):
        add("copyAround", 0, 2)
    elif s.startswith("@a = $game_variables[18]"):
        add("readHighestFloor", "V172")
    elif s.startswith("event_jump_to_you"):
        add("jumpToPlayer", int(re.search(r"\d+", s)[0]))
    elif s.startswith(("jump_chain(", "set_move_transparent(")):
        add(
            "cyclePositions",
            ",".join(re.findall(r"\d+", s)),
            s.startswith("jump_chain"),
        )
    elif s.startswith("a = $data_enemies[11].atk"):
        add("raiseSilverAttack")
    elif s.startswith("$game_self_switches[[@map_id,32,"):
        add("setEventSwitch", 32, "A", False)
        add("fillWalls", 32)
    elif s.startswith("for eid in 61..68") or re.fullmatch(
        r'\$game_map\.events\[@event_id\]\.event\.name=\s*\\?\s*"怪物(?:011b|019|023|041)"',
        s,
    ):
        # Combat IDs for these forms are compiled into their enemy blueprints.
        pass
    elif s.startswith("for i in 25..32") or s.startswith(
        '$game_map.events[36].event.name="dead"'
    ):
        # The same variable removes these actors' active page.
        pass
    elif (
        "$game_map.events[@event_id" in s
        and ".event.name=" in s
        and any(name in s for name in ('"暗墙"', '"黄门"', '"蓝门"'))
    ):
        key = "KEY_Y" if '"黄门"' in s else "KEY_B" if '"蓝门"' in s else ""
        add("setGateKey", key)
    elif s.startswith("if $game_party"):
        add("checkDefeat")
    elif "hp-=600" in s:
        for key, val in [("HP", -600), ("ATK", -90), ("DEF", -90)]:
            add("changeStat", key, val)
    elif "str*=0.97" in s:
        add("weaken", 97)
    elif "copy_cover" in s:
        add("fillWithKeys", 10)
    elif "DynamicEventManager.copy(" in s:
        if "怪物" in s:
            add("changeMonster", 30, ENEMIES[int(re.search(r"怪物(\d+)", s)[1])])
        for call in re.findall(r"DynamicEventManager.copy\(([^)]*)\)", s):
            args = [int(x) for x in call.split(",")]
            add("spawnCopies", *(args + [-1, -1])[:4])
    elif "for i in 54..55" in s:
        pass  # movement locks have no graphic or collision
    elif "for i in" in s:
        lo, hi = map(int, re.findall(r"for i in (\d+)\.\.(\d+)", s)[0])
        add("setGroupActive", lo, hi, "false" in s)
    elif "make_enemy_alive" in s:
        pass  # setGroupActive also persists this change
    elif "x = $game_variables[196]" in s:
        add("visitShop", int(re.search(r"max\(x, (\d+)\)", s)[1]))
    elif "怪物016" in s:
        add("changeMonster", 0, "Mage")
    elif "mapdamage_refresh" in s or s == "$mapdamage_obj.refresh":
        add("refreshDamage")
    else:
        raise ValueError(s)


# Cutscene controllers are often invisible and several cells away from
# the speaker. Resolve these at import time so every reference stays editable.
SPEAKERS = {
    (24, 38): 39,  # 3F audience with the ruler
    (25, 40): 26,  # moving slime
    (26, 38): 30,  # disguised captain
    (31, 34): 30,  # captain's ambush
    (31, 53): 52,  # thief after the battle
    (31, 57): 30,  # captain's second encounter
}


def speaker_tag(map_id, event_id, speaker):
    if not speaker:
        return ""
    # The protagonist and the ruler have deliberately different spellings.
    if speaker == "盐铁桶子":
        return "PLAYER"
    # Off-screen voices use their own source event as the sound origin.
    return f"E{SPEAKERS.get((map_id, event_id), event_id):02}"


def compile_page(n, e, pid, p):
    f = Flow()
    add = f.add
    cmds = p["list"]
    texts = dict(messages(cmds))
    speaker = ""
    pending = {}
    stack = []
    sequence_frames = 0
    for i, c in enumerate(cmds):
        code = c["code"]
        a = c["parameters"]
        key = prefix(n, e["id"], pid, i)
        if code in (411, 412) and not stack:
            continue
        if code in (0, 108, 408, 401, 509, 655, 104, 115):
            continue
        if code == 101:
            speaker = speaker_tag(n, e["id"], texts[i][0])
            add(
                "GlobalFunctions.Dialogue.ShowMessageByTag",
                "{" + key + "_NAME}" if texts[i][0] else "",
                "{" + key + "}",
                speaker,
            )
        elif code == 102:
            idx = add(
                "GlobalFunctions.Dialogue.ShowSelection",
                "",
                ["{" + key + f"_OPT{j}" + "}" for j in range(len(a[0]))],
                speaker,
                True,
            )
            stack.append([idx, [], f.col, f.row, a[1], False])
            f.tails = []
        elif code in (402, 403, 411):
            ctx = stack[-1]
            idx, tails, col, row, cancel, _ = ctx
            tails.extend(f.tails)
            pin = 1 if code == 411 else 4 if code == 403 else a[0]
            f.row += int(pin != 0)
            f.col = col
            f.tails = [(idx, pin)]
            if code == 402 and pin == cancel - 1 and cancel != 5:
                f.tails.append((idx, 4))
            ctx[5] = True
        elif code in (404, 412):
            idx, tails, col, row, cancel, has_else = stack.pop()
            if not has_else:
                tails.append((idx, 1))
            f.tails.extend(tails)
            f.col = max(
                [f.col] + [f.nodes[node]["pos"][0] // 520 + 1 for node, _ in f.tails]
            )
        elif code == 111:
            if a[0] == 0 and a[1] == 9:
                continue
            if a[0] == 0:
                idx = add("testRequirement", "S" + str(a[1]), 1 - a[2])
            elif a[0] == 6:
                assert a == [6, -1, 4]
                idx = add("testRequirement", "FacingLeft", 1)
            elif a[0] == 1:
                assert a == [1, 136, 1, 172, 1]
                idx = add("testRequirement", "MerchantPrice", 1)
            else:
                idx = add(
                    "testRequirement",
                    {2: "A", 7: "GOLD", 8: "KEY_B"}[a[0]],
                    a[1] if a[0] == 7 else 1 - a[2] if a[0] == 2 else 1,
                )
            stack.append([idx, [], f.col, f.row, 0, False])
        elif code == 106:
            if (n, e["id"], pid) == (35, 69, 1):
                # Keep the opening cue. Give each launched arm another half
                # second (20 XP frames), including before the sequence repeats.
                if sequence_frames:
                    sequence_frames += 20
                sequence_frames += a[0] * 2
                add("waitUntilFrame", sequence_frames)
            else:
                add("GlobalFunctions.Scene.AddTimer", a[0] / 20, False)
        elif code == 121:
            if (n, e["id"], a[0]) == (29, 11, 92):
                # Arm the key trap only after openGate sets the door's self switch.
                add("testRequirement", "A", 1)
            if a[0] != 10:
                add("setFlag", "S" + str(a[0]), 1 - a[2])
        elif code == 122:
            if a == [172, 172, 3, 0, 20]:
                add("multiplyFlag", "V172", 20)
                continue
            if a == [136, 136, 0, 7, 2]:
                add("readGold", "V136")
                continue
            if a[0] in (9, 11, 20, 78):
                pending[a[0]] = a[4]
            else:
                add(
                    "setFlag" if a[2] == 0 else "addFlag",
                    "V" + str(a[0]),
                    a[4] * (-1 if a[2] == 2 else 1),
                )
        elif code == 123:
            add("setLocal", a[0], a[1] == 0)
        elif code == 125:
            if a[1] == 1:
                add("payFromVariable", "V" + str(a[2]))
            else:
                add("changeStat", "GOLD", a[2] * (-1 if a[0] else 1))
        elif code == 126:
            add("giveItem", ITEMS[a[0]], a[3] * (-1 if a[1] else 1))
        elif code == 317:
            add("changeStat", "ATK" if a[1] == 2 else "DEF", a[4])
        elif code == 117:
            common = a[0]
            if common == 1:
                add("fight")
            elif common in (2, 3):
                stat, val = {
                    2: {1: ("HP", 50), 2: ("HP", 200)},
                    3: {1: ("ATK", 1), 51: ("DEF", 1)},
                }[common][pending[9 if common == 2 else 11]]
                if n in FLOORS[11:]:
                    # The original uses inclusive ranges for red bottles/gems
                    # and exclusive ranges for blue ones. At 20F blue reuses V136.
                    if n != FLOORS[20] or (stat == "ATK" or stat == "HP" and val == 50):
                        add("setFlag", "V136", 2)
                    add("collectScaledStat", stat, val)
                else:
                    add("collectStat", stat, val)
            elif common == 4:
                add(
                    "openGate",
                    {
                        "黄门": "KEY_Y",
                        "蓝门": "KEY_B",
                        "红门": "KEY_R",
                        "蛋门": "EggKey",
                    }.get(e["name"], ""),
                )
            elif common == 5:
                add("GlobalFunctions.Scene.AddTimer", 0.05, False)
            elif common == 24:
                # The map supplies the section BGM. 18F also has a conditional music page.
                pass
            elif common == 33:
                add("playEffect", -1, 8)
                add("GlobalFunctions.Scene.AddTimer", 1.5, False)
                add("nuclearDamage")
                add("GlobalFunctions.Scene.AddTimer", 0.75, False)
                add("checkDefeat")
            elif common == 11:
                add("collectItem", ITEMS[pending[20]])
            elif common == 13:
                add("setLocal", "A", True)
            elif common == 14:
                add("openShop")
            elif common == 12:
                add("defeat")
            elif common == 22:
                add("rememberPositions")
            elif common in (31, 32):
                add("lightning", common == 31)
            else:
                raise ValueError((n, e["id"], a))
        elif code == 116:
            add("eraseUntilExit")
        elif code == 201:
            add("transfer", "Floor02", a[2], a[3])
            # The destination scene restores its own lighting after the prison transfer.
            if n == 24:
                break
        elif code == 202:
            add("placeActor", a[0], a[2], a[3])
        elif code == 207:
            add("playEffect", a[0], a[1])
        elif code == 209:
            add("startRoute", a[0], route(a[1]["list"]))
        elif code == 210:
            add("waitForRoutes")
        elif code == 223:
            add(
                "GlobalFunctions.ScreenEffects.ChangeScreenTone",
                *[int(a[0][x]) for x in ("red", "green", "blue", "gray")],
                a[1] / 20,
            )
        elif code == 241:
            add(
                "playMusic",
                "/Game/Assets/Musics/" + a[0]["name"] + ".mp3",
                a[0]["volume"],
                a[0]["pitch"] / 100,
            )
        elif code == 250:
            name = a[0]["name"]
            file = next(x for x in (ROOT / "Assets/Sounds").iterdir() if x.stem == name)
            add(
                "playSound",
                "/Game/Assets/Sounds/" + file.name,
                a[0]["volume"],
                a[0]["pitch"] / 100,
            )
        elif code == 251:
            add("stopSound")
        elif code == 355:
            lines = [a[0]]
            for x in cmds[i + 1 :]:
                if x["code"] != 655:
                    break
                lines.append(x["parameters"][0])
            script(add, "\n".join(lines))
        else:
            raise ValueError((n, e["id"], code, a))
    assert not stack
    return f
