from source import *

# The same graph verbs are available on ordinary tower actors and combatants.
methods = {
    "startCountdown": "",
    "setFlag": "name:string value:int",
    "addFlag": "name:string amount:int",
    "setLocal": "key:string enabled:bool",
    "changeStat": "stat:string delta:int",
    "collectScaledStat": "stat:string amount:int",
    "collectStat": "stat:string amount:int",
    "giveItem": "item:string count:int",
    "collectItem": "item:string",
    "weaken": "percent:int",
    "playSound": "file:string volume:int pitch:float",
    "stopSound": "",
    "playMusic": "file:string volume:int pitch:float",
    "transfer": "map:string x:int y:int",
    "placeActor": "event:int x:int y:int",
    "startRoute": "event:int route:string skipBlocked:bool",
    "walkToStair": "event:int stair:int rowOnly:bool",
    "walkThroughTo": "event:int x:int y:int",
    "waitForRoutes": "",
    "fight": "",
    "repeatEvent": "",
    "openGate": "key:string",
    "playEffect": "event:int animation:int",
    "lightning": "returnToStairs:bool",
    "explode": "radius:int animation:int",
    "checkDefeat": "",
    "defeat": "",
    "spawnCopies": "event:int count:int x:int y:int",
    "fillWithKeys": "event:int",
    "setGroupActive": "first:int last:int active:bool",
    "changeMonster": "event:int id:string",
    "refreshDamage": "",
    "openShop": "",
    "queueAscent": "",
    "startKeyTrial": "",
    "restoreTrialKeys": "",
    "saveTrialHP": "",
    "restoreTrialHP": "",
    "readYellowKeys": "",
    "scatterTrialDoors": "",
    "relocateDoor": "",
    "ascendPassage": "targetFloor:int interval:float",
    "transferPassage": "map:string x:int y:int delay:float fade:float hold:float",
    "rememberPositions": "",
    "fillWalls": "event:int",
    "copyAround": "event:int radius:int",
    "readHighestFloor": "key:string",
    "waitUntilFrame": "frame:int",
    "jumpToPlayer": "event:int",
    "cyclePositions": "events:string jump:bool",
    "raiseSilverAttack": "",
    "setEventSwitch": "event:int key:string value:bool",
    "setGateKey": "key:string",
    "visitShop": "rank:int",
    "multiplyFlag": "key:string factor:int",
    "readGold": "key:string",
    "payFromVariable": "key:string",
    "nuclearDamage": "",
    "setEventName": "event:int name:string",
    "setCaptainPitch": "",
    "playCaptainVoice": "file:string",
    "playerJumpTo": "event:int",
    "jumpToCell": "x:int y:int",
    "jumpRandom": "distance:int",
    "coverMap": "event:int",
    "refreshCaptains": "",
    "smashDamage": "",
    "eraseUntilExit": "",
    "testRequirement": "test:string amount:int",
}
latent = {
    "ascendPassage",
    "waitUntilFrame",
    "fight",
    "repeatEvent",
    "lightning",
    "openGate",
    "waitForRoutes",
    "walkToStair",
    "walkThroughTo",
    "openShop",
    "collectItem",
}
for name, base in [
    ("TowerEvent", "ConditionalActor"),
    ("TowerEnemy", "Enemy"),
    ("TrialStair", "Teleporter"),
]:
    path = "Source.MapActors." + name
    lines = [
        "local _METADATA = {",
        f"    {name} = {{",
        "        moduleReturn = true,",
        '        attrs = { "profile" },',
        f'        bases = {{ {{ "Source.MapActors.{base}", "{base}" }} }},',
        '        profile = { type = "string", default = "" },',
    ]
    for i in range(1, 3 if name == "TrialStair" else 9):
        lines.append(
            '        onPage%d = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },'
            % i
        )
    if name == "TowerEnemy":
        lines.append(
            '        onRepeat = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },'
        )
    for fn, args in methods.items():
        if fn == "repeatEvent" and name != "TowerEnemy":
            continue
        if fn == "queueAscent" and name != "TrialStair":
            continue
        if name == "TrialStair" and fn not in {
            "setFlag",
            "setLocal",
            "restoreTrialKeys",
            "restoreTrialHP",
            "queueAscent",
        }:
            continue
        params = [s.split(":") for s in args.split()]
        names = ", ".join('"' + k + '"' for k in ["self", *[k for k, v in params]])
        types = ", ".join(
            [f'self = {{ "{path}", "{name}" }}', *[f'{k} = "{v}"' for k, v in params]]
        )
        defaults = '[1] = "self", [4] = false' if fn == "startRoute" else '[1] = "self"'
        lines.extend(
            [
                f"        {fn} = {{",
                '            type = "function",',
                f"            parameters = {{ {names}, {types} }},",
                f"            default = {{ {defaults} }},",
            ]
        )
        if fn in latent:
            states = (
                '{ "Started", "Finished", Started = { 0 }, Finished = { 1 } }'
                if fn in ("walkToStair", "walkThroughTo")
                else '{ "Finished", Finished = { true } }'
            )
            lines.extend(
                [
                    '            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },',
                    "            Latent = true,",
                    f"            LatentStates = {states}",
                ]
            )
        elif fn == "testRequirement":
            lines.extend(
                [
                    '            ["return"] = { "result", result = "bool" },',
                    '            ExecSplit = { "Yes", "No", Yes = { true }, No = { false } }',
                ]
            )
        else:
            lines.extend(
                [
                    '            ["return"] = {},',
                    '            ExecSplit = { "default", default = "nil" }',
                ]
            )
        lines.append("        },")
    lines.extend(["    }", "}", "", "return _METADATA", ""])
    (ROOT / f"Scripts/Source/MapActors/{name}_meta.lua").write_text("\n".join(lines))
