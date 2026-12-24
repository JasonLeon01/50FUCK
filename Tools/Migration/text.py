from source import *


def messages(cmds):
    for index, c in enumerate(cmds):
        args = c["parameters"]
        if c["code"] == 101:
            lines = [args[0]]
            for line in cmds[index + 1 :]:
                if line["code"] != 401:
                    break
                lines.append(line["parameters"][0])
            full = re.sub(r"\\v\[(\d+)\]", r"{V\1}", "\n".join(lines))
            match = re.match(r"\\m\[([^]]+)\]", full)
            yield (
                index,
                (match[1] if match else "", full[match.end() :] if match else full),
            )
        if c["code"] == 102:
            yield index, args[0]


def prefix(n, e, p, c):
    return f"M{n:03}_E{e:02}_P{p}_{c:02}"


def description(text):
    # XP stores the inventory category after the visible description.
    return re.sub(
        r"\s*@(钥匙类|辅助类|宝物类|恢复类|宝石类|装备类|永久道具)\s*\Z", "", text
    )


def extract():
    ui = dict(
        BRAVOR="盐铁桶子",
        BRAVOR_DESC="马桶之国的勇士",
        TITLE_START="新游戏",
        TITLE_CONTINUE="继续",
        TITLE_EXIT="退出",
        TOWER_TITLE="50层魔塔",
        TOWER_THEME="但是要把盐铁桶子整到死",
        TOWER_SPONSOR="金牌赞助：骑士队长",
        TOWER_OPEN="序章",
        TOWER_FLOOR="魔塔 第 %d 层",
        TOWER_FAILURE="FUCKED×%d",
        TOWER_SWORD="铁剑",
        TOWER_SHIELD="铁盾",
        TOWER_SILVER_SWORD="银剑",
        TOWER_KNIGHT_SWORD="骑士剑",
        TOWER_HOLY_SWORD="圣剑",
        TOWER_KNIGHT_SHIELD="骑士盾",
        TOWER_HOLY_SHIELD="圣盾",
        TOWER_SACRED_SHIELD="神圣盾",
        TOWER_SACRED_SWORD="神圣剑",
        TOWER_SILVER_SHIELD="银盾",
        S_FIRST=xp("Skills")[5]["name"].split(":")[0],
        S_FIRST_DESC=xp("Skills")[5]["description"],
        S_RETALIATION=xp("Skills")[15]["name"].split(":")[0],
        S_RETALIATION_DESC=xp("Skills")[15]["description"],
        TOWER_DEFEAT="结局一：失败\n勇士被击败了\n您的分数为{Score}",
        TOWER_VICTORY="结局三：胜利\n在一千零一夜后，勇士成功战♂胜了魔王。\n您的分数为{Score}",
        H5MOTA_CHOOSE="请选择榜单",
        H5MOTA_NEXT="下一页",
        H5MOTA_SKIP="不提交",
        H5MOTA_NAME="用户名或 h5mota ID",
        H5MOTA_ANONYMOUS="留空可匿名提交。",
        H5MOTA_SEND="提交成绩",
        H5MOTA_SEND_ANONYMOUS="匿名提交",
        H5MOTA_SENDING="正在提交成绩…",
        H5MOTA_SUCCESS="成绩已提交。",
        H5MOTA_FAILED="成绩提交失败。",
        H5MOTA_UNKNOWN="暂时无法确认成绩是否已提交。",
        H5MOTA_CONTINUE="继续",
        H5MOTA_CANCEL="取消",
        H5MOTA_DONE="完成",
        TOWER_FLY_DISABLED="当前楼层不支持此功能！",
        TOWER_ONE="1",
        TOWER_SHOP="商店",
        TOWER_PRICE="花{ShopPrice}枚金币，您可以：",
        TOWER_TIME="%02d:%02d",
        TOWER_DOWN="下楼口",
        TOWER_UP="上楼口",
        TOWER_STAIRS="必须在楼梯口才能使用楼层传送器！",
        TOWER_NO_SHOP="没有到达过任何商店！",
        TOWER_NORMAL="普通",
        TOWER_HARD="饭桶",
        TOWER_DAMAGE="伤害",
        TOWER_CRITICAL="临界",
        TOWER_PREV="上一页对话",
        TOWER_NEXT="下一页对话",
        TOWER_NO_GOLD="您的金币不足{ShopPrice}枚,无法交易！",
    )
    for i in FLOOR_NUMBER.values():
        ui[f"TOWER_{i:02}"] = f"魔塔 第 {i} 层"
    for i in ITEMS:
        data = xp("Items")[i]
        ui[f"ITEM_{i:03}"] = data["name"]
        ui[f"ITEM_{i:03}_DESC"] = description(data["description"])
    for i in ENEMIES:
        ui[f"MON_{i:03}"] = xp("Enemies")[i]["name"]
    ui.update(
        TOWER_UNBEATABLE="????",
        S_HARD="饭桶",
        S_HARD_DESC=xp("Skills")[4]["description"],
    )
    for i, key in (
        (7, "HalfDefense"),
        (10, "ArmorBreak"),
        (18, "Multiply"),
        (17, "Backstep"),
        (21, "Progressive"),
        (27, "Chaos"),
        (9, "Domain"),
        (24, "Flank"),
        (25, "Blockade"),
        (8, "MultiHit"),
    ):
        ui["S_" + key.upper()] = xp("Skills")[i]["name"].split(":")[0]
        ui["S_" + key.upper() + "_DESC"] = xp("Skills")[i]["description"]
    story = {}
    switches = set()
    variables = set()
    for n in [2, *FLOOR_NUMBER]:
        for e in sorted(source_map(n)["events"].values(), key=lambda e: e["id"]):
            for page, p in enumerate(e["pages"], 1):
                for i, entry in messages(p["list"]):
                    k = prefix(n, e["id"], page, i)
                    if isinstance(entry, list):
                        for j, opt in enumerate(entry):
                            story[k + f"_OPT{j}"] = opt
                    else:
                        if entry[0]:
                            story[k + "_NAME"] = entry[0]
                        story[k] = entry[1]
                cond = p["condition"]
                for key in ["switch1", "switch2", "variable"]:
                    if cond[key + "_valid"]:
                        (switches if key != "variable" else variables).add(
                            cond[key + "_id"]
                        )
                for c in p["list"]:
                    if c["code"] in [121, 122]:
                        a, b = c["parameters"][:2]
                        (switches if c["code"] == 121 else variables).update(
                            range(a, b + 1)
                        )
    system = xp("System")
    v = {f"S{i}": [0, system["switches"][i] or ""] for i in sorted(switches)}
    v.update(
        {
            f"V{i}": [0, system["variables"][i] or ""]
            for i in sorted(variables | {196, 28, 29})
        }
    )
    v.update(
        SilverAttackBonus=[0, "未封印的盐银桶子攻击增量"],
        DanceStairsHidden=[0, "18层舞动期间封闭楼梯"],
        ShopPrice=[20, "商店本次价格"],
        Score=[0, "结局分数"],
        OpeningStage=[0, "序章进度"],
    )
    ui.update({name: name for name in ("生命榜", "被坑死次数最少榜", "被坑死次数最多榜")})
    return ui, story, v


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(
        description="Export source text and initial variable values for the editor."
    )
    parser.add_argument("output", type=Path)
    target = parser.parse_args().output
    target.mkdir(parents=True, exist_ok=True)
    ui, story, v = extract()
    for name, data in [("ui", ui), ("story", story), ("variables", v)]:
        (target / (name + ".json")).write_text(json.dumps(data, ensure_ascii=False))
