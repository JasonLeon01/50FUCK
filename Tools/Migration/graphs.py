"""Compile XP editor commands to editable Ludork graph nodes and execution links."""

from itertools import groupby

from source import *
from text import messages, prefix


class Flow:
    def __init__(self):
        self.subgraphs = {}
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


def route(commands, *, extended=False):
    out = []
    for x in commands:
        c = x["code"]
        a = x["parameters"]
        if extended and c == 30:
            # Autonomous frequency is reloaded with the new page; forced routes run continuously.
            continue
        if extended and c == 29:
            out.append("speed:" + str(a[0]))
            continue
        if c == 44:
            sound = a[0]
            out.append(f"sound:{sound['name']}:{sound['volume']}:{sound['pitch']}")
            continue
        if c == 45:
            out.append(
                {
                    "event_jump_to_you(@id)": "jumpPlayer",
                    "event_jump_rand_dist(@id, 8)": "jumpAway:8",
                }[a[0]]
            )
            continue
        if c == 41:
            assert a == ["nima", 0, 4, 0]
            out.append("finalForm")
            continue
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


def late_script(add, s):
    line = s.replace(chr(92) + "\n", "").strip()
    if m := re.fullmatch(
        r'\$game_map\.events\[(@event_id|\d+)\]\.event\.name\s*=\s*"([^"]+)"', line
    ):
        event = 0 if m[1] == "@event_id" else int(m[1])
        if monster := re.fullmatch(r"怪物(\d+)b?", m[2]):
            add("changeMonster", event, ENEMIES[int(monster[1])])
        else:
            add("setEventName", event, m[2])
    elif line.startswith("for i in 46..53"):
        for event in range(46, 54):
            add("changeMonster", event, ENEMIES[55])
    elif m := re.fullmatch(
        r'\$game_self_switches\[\[\$game_map.map_id, 35,\s*"([AB])"\]\] = false', line
    ):
        add("setEventSwitch", 35, m[1], False)
    elif line.startswith("zz = 12 - $game_variables[221]"):
        add("setCaptainPitch")
    elif m := re.fullmatch(
        r'Audio.se_play\("Audio/SE/([^"]+)",\s*@vvvv, @pppp\)', line
    ):
        add("playCaptainVoice", "/Game/Assets/Sounds/" + m[1] + ".wav")
    elif m := re.fullmatch(r"you_jump_to_event\((\d+)\)", line):
        add("playerJumpTo", int(m[1]))
    elif m := re.fullmatch(r"event_jump_to\(@event_id, (\d+), (\d+)\)", line):
        add("jumpToCell", int(m[1]), int(m[2]))
    elif line == "event_jump_rand(@event_id)":
        add("jumpRandom", 0)
    elif m := re.fullmatch(r"DynamicEventManager.copy_cover\((\d+)\)", line):
        add("coverMap", int(m[1]))
    else:
        script(add, s)


def script(add, s):
    if s.startswith("c4("):
        args = list(map(int, re.findall(r"\d+", s[3:])))
        add("explode", args[0], args[1] if len(args) > 1 else 6)
    elif s.startswith("@addhp = $game_variables[215]"):
        add("restoreTrialHP")
    elif s.startswith("@addhp"):
        amount = int(re.search(r"@addhp\s*=\s*(-?\d+)", s)[1])
        if amount == 1145141919810:
            add("nuclearDamage")
        else:
            add("changeStat", "HP", -amount)
    elif s.startswith("do_boom_event"):
        match = re.fullmatch(r"do_boom_event\((@event_id|\d+), (\d+)\)", s)
        add(
            "copyAround", 0 if match[1] == "@event_id" else int(match[1]), int(match[2])
        )
    elif s.startswith("$game_variables[213] = []"):
        add("startKeyTrial")
    elif s.startswith("for i in 1..3") and "$game_variables[213]" in s:
        add("restoreTrialKeys")
    elif s.startswith("for eid in 10..12"):
        add("scatterTrialDoors")
    elif s == "randmove(@event_id)":
        add("relocateDoor")
    elif s.startswith('$game_map.events[10].event.name="暗墙"'):
        # Both target actors already have this name and their breakable attribute.
        pass
    elif s.startswith('$game_map.events[6].event.name="怪物038b"'):
        pass  # 50F E06 uses its combat blueprint on the transformed page.
    elif s.rstrip().endswith('"怪物007"'):
        add("changeMonster", 0, ENEMIES[7])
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
        and any(name in s for name in ('"暗墙"', '"黄门"', '"蓝门"', '"红门"'))
    ):
        key = (
            "KEY_Y"
            if '"黄门"' in s
            else "KEY_B"
            if '"蓝门"' in s
            else "KEY_R"
            if '"红门"' in s
            else ""
        )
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
    (31, 57): 30,
    (19, 2): 8,
    (41, 2): 7,
    (50, 36): 35,  # 32F captain at the wave entrance
    (51, 40): 47,  # 33F mobile captain
    (58, 16): 33,
    (66, 18): 19,
    (66, 23): 19,
    (44, 12): 11,  # captain's second encounter
}


def speaker_tag(map_id, event_id, speaker):
    if not speaker:
        return ""
    # The protagonist and the ruler have deliberately different spellings.
    if speaker in ("盐铁桶子", "勇士"):
        return "PLAYER"
    if (map_id, event_id) == (59, 41):
        return "E42" if speaker == "盐金桶子" else "E40"
    if (map_id, event_id) == (45, 11) and speaker == "公主":
        return "E09"
    # Off-screen voices use their own source event as the sound origin.
    return f"E{SPEAKERS.get((map_id, event_id), event_id):02}"


def wall_captain_paths(controller, captain):
    """Convert E47's through routes to absolute corners, carrying its position across battles."""
    directions = {1: (0, 1), 2: (-1, 0), 3: (1, 0), 4: (0, -1)}
    x, y = captain["x"], captain["y"]
    paths = {}
    for page, data in enumerate(controller["pages"], 1):
        for i, cmd in enumerate(data["list"]):
            a = cmd["parameters"]
            if cmd["code"] == 202 and a[:2] == [47, 0]:
                x, y = a[2:4]
            if cmd["code"] != 209 or a[0] != 47:
                continue
            commands = a[1]["list"]
            if commands[0]["code"] != 37:
                continue
            end = next(
                j
                for j in range(1, len(commands))
                if commands[j]["code"] not in directions
            )
            corners = []
            for direction, steps in groupby(commands[1:end], key=lambda c: c["code"]):
                dx, dy = directions[direction]
                distance = sum(1 for _ in steps)
                x, y = x + dx * distance, y + dy * distance
                corners.append((x, y))
            assert corners
            paths[page, i] = corners, commands[end:]
    return paths


def compile_page(n, e, pid, p):
    f = Flow()
    add = f.add
    cmds = p["list"]
    texts = dict(messages(cmds))
    speaker = ""
    pending = {}
    stack = []
    sequence_frames = 0
    skip_until = -1
    wall_paths = (
        wall_captain_paths(e, source_map(n)["events"]["47"])
        if (n, e["id"]) == (51, 40)
        else {}
    )
    for i, c in enumerate(cmds):
        if i <= skip_until:
            continue
        code = c["code"]
        a = c["parameters"]
        key = prefix(n, e["id"], pid, i)
        if n in FLOORS[31:] and code == 111 and a == [0, 9, 0]:
            # CE17 owns the XP map-refresh lock. Ludork initializes the map before dispatch.
            assert cmds[i + 1]["code"] == 115
            skip_until = i + 1
            continue
        if n in FLOORS[31:] and code == 115:
            if not stack:
                break
            f.tails = []
            continue
        if n in FLOORS[31:] and code == 112:
            end = next(j for j in range(i + 1, len(cmds)) if cmds[j]["code"] == 413)
            body = cmds[i + 1 : end]
            assert (
                not any(c["code"] for c in cmds[end + 1 :]) and body[0]["code"] == 106
            )
            # Each iteration needs fresh Ludork latent operations and their node-result cache.
            f.subgraphs["onRepeat"] = compile_page(n, e, pid, {"list": body})
            add("repeatEvent")
            break
        if code in (411, 412) and not stack:
            continue
        if code in (0, 108, 408, 401, 509, 655, 104, 115):
            continue
        if (n, e["id"], code) == (43, 13, 112):
            end = next(j for j in range(i + 1, len(cmds)) if cmds[j]["code"] == 413)
            body = [c for c in cmds[i + 1 : end] if c["code"] != 0]
            assert [c["code"] for c in body] == [122, 106, 117, 111, 113, 412]
            assert body[0]["parameters"] == [2, 2, 1, 0, 1] and body[2][
                "parameters"
            ] == [25]
            condition = body[3]["parameters"]
            assert condition[:3] == [1, 2, 0] and condition[4] == 1
            add("ascendPassage", condition[3], body[1]["parameters"][0] / 20)
            skip_until = end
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
                assert a[1] == -1
                idx = add(
                    "testRequirement",
                    {2: "FacingDown", 4: "FacingLeft", 6: "FacingRight"}[a[2]],
                    1,
                )
            elif a[0] == 12:
                if a[1] == "do_sexy_enemy(@event_id, 0)":
                    idx = add("testRequirement", "Backstep", 0)
                elif a[1] == "$game_party.actors[0].hp > 2000":
                    idx = add("testRequirement", "HPAbove", 2000)
                else:
                    match = re.fullmatch(
                        r"\[([0-9,]+)\].include\?\(\$game_variables\[176\]\)", a[1]
                    )
                    idx = add("testRequirement", "V176in" + match[1], 0)
            elif a[0] == 1:
                if a == [1, 136, 1, 172, 1]:
                    idx = add("testRequirement", "MerchantPrice", 1)
                elif n in FLOORS[31:]:
                    assert a[2] == 0
                    idx = add(
                        "testRequirement",
                        f"V{a[1]}" + {0: "=", 1: ">=", 4: "<"}[a[4]],
                        a[3],
                    )
                else:
                    assert a[1:3] == [136, 0] and a[4] == 1
                    idx = add("testRequirement", "V136", a[3])
            else:
                idx = add(
                    "testRequirement",
                    ITEMS[a[1]] if a[0] == 8 else {2: "A", 7: "GOLD"}[a[0]],
                    a[1] if a[0] == 7 else 1 - a[2] if a[0] == 2 else 1,
                )
            stack.append([idx, [], f.col, f.row, 0, False])
        elif code == 106:
            if (n, e["id"], pid) == (35, 69, 1):
                # RM command 106 waits two 40 Hz ticks per editor unit.
                # jumpToPlayer is non-blocking: every arm lands on its own route.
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
            if a == [215, 215, 0, 4, 1, 2]:
                add("saveTrialHP")
                continue
            if a == [136, 136, 0, 3, 1]:
                add("readYellowKeys")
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
                    if (
                        FLOOR_NUMBER[n] % 10
                        or stat == "ATK"
                        or stat == "HP"
                        and val == 50
                    ):
                        add("setFlag", "V136", (FLOOR_NUMBER[n] + 9) // 10)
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
            elif common == 7:
                assert n in (19, 41, 50) and e["id"] == 2
                add("queueAscent")
            elif common == 10:
                add("refreshDamage")
            elif common == 36:
                add("refreshCaptains")
            elif common == 35:
                add("playEffect", -1, 18)
                add("GlobalFunctions.Scene.AddTimer", 1, False)
                add("smashDamage")
                add("GlobalFunctions.Scene.AddTimer", 0.35, False)
                add("checkDefeat")
            elif common == 34:
                damage = int(re.fullmatch(r"齿轮(\d+)", e["name"])[1])
                add("changeStat", "HP", -damage)
                add("playSound", "/Game/Assets/Sounds/attack.wav", 80, 1.0)
                add("checkDefeat")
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
            destination = f"Floor{FLOOR_NUMBER[a[1]]:02}"
            if (n, e["id"]) == (43, 13):
                # The source interpreter loses its event ID on map change. Finish
                # the switch and fade on the destination scene without a self switch.
                tail = [cmd for cmd in cmds[i + 1 :] if cmd["code"]]
                assert [cmd["code"] for cmd in tail] == [121, 106, 223, 106, 123]
                assert tail[0]["parameters"] == [22, 22, 0] and tail[-1][
                    "parameters"
                ] == ["A", 0]
                tone, duration = tail[2]["parameters"]
                assert not any(tone[k] for k in ("red", "green", "blue", "gray"))
                add(
                    "transferPassage",
                    destination,
                    a[2],
                    a[3],
                    tail[1]["parameters"][0] / 20,
                    duration / 20,
                    tail[3]["parameters"][0] / 20,
                )
                break
            add("transfer", destination, a[2], a[3])
            # The destination scene restores its own lighting after the prison transfer.
            if n == 24:
                break
        elif code == 202:
            add("placeActor", a[0], a[2], a[3])
        elif code == 207:
            add("playEffect", a[0], a[1])
        elif code == 209:
            movement = a[1]
            remaining = None
            if (n, e["id"], pid) == (50, 36, 4):
                # The captain can finish combat anywhere along the L-shaped corridor.
                # First reach the stair row in his own column, then walk to E02 itself.
                commands = movement["list"]
                row_only = commands[0]["code"] == 38
                assert a[0] == 35 and commands[0]["code"] in (37, 38)
                walk = add("walkToStair", a[0], 2, row_only)
                f.tails = [(walk, 1)]  # Ludork's Finished movement output
                direction = 4 if row_only else 3
                end_of_walk = next(
                    j
                    for j in range(1, len(commands))
                    if commands[j]["code"] != direction
                )
                remaining = commands[end_of_walk:]
            elif (pid, i) in wall_paths:
                corners, remaining = wall_paths[pid, i]
                for x, y in corners:
                    walk = add("walkThroughTo", a[0], x, y)
                    f.tails = [(walk, 1)]
            if remaining is not None:
                tail = route(remaining, extended=True)
                if tail:
                    add("startRoute", a[0], tail, movement["skippable"])
                else:
                    skip_until = next(
                        j for j in range(i + 1, len(cmds)) if cmds[j]["code"] != 509
                    )
                    assert cmds[skip_until]["code"] == 210
                continue
            params = [
                a[0],
                route(
                    movement["list"],
                    extended=n in FLOOR_NUMBER and FLOOR_NUMBER[n] >= 21,
                ),
            ]
            if movement["skippable"]:
                params.append(True)
            add("startRoute", *params)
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
                "/Game/Assets/Musics/"
                + a[0]["name"]
                + (".ogg" if a[0]["name"] == "关羽之歌" else ".mp3"),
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
            if n == 45 and lines == ["DynamicEventManager.copy(9, 50)"]:
                template = source_map(n)["events"]["9"]
                add("spawnCopies", 9, 50, template["x"], template["y"])
            else:
                (late_script if n in FLOORS[31:] else script)(add, "\n".join(lines))
        else:
            raise ValueError((n, e["id"], code, a))
    assert not stack
    return f
