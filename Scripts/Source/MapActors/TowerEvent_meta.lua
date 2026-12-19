local _METADATA = {
    TowerEvent = {
        moduleReturn = true,
        attrs = { "profile" },
        bases = { { "Source.MapActors.ConditionalActor", "ConditionalActor" } },
        profile = { type = "string", default = "" },
        onPage1 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage2 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage3 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage4 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage5 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage6 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage7 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage8 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        startCountdown = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setFlag = {
            type = "function",
            parameters = { "self", "name", "value", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, name = "string", value = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        addFlag = {
            type = "function",
            parameters = { "self", "name", "amount", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, name = "string", amount = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setLocal = {
            type = "function",
            parameters = { "self", "key", "enabled", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string", enabled = "bool" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        changeStat = {
            type = "function",
            parameters = { "self", "stat", "delta", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, stat = "string", delta = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        collectScaledStat = {
            type = "function",
            parameters = { "self", "stat", "amount", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, stat = "string", amount = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        collectStat = {
            type = "function",
            parameters = { "self", "stat", "amount", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, stat = "string", amount = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        giveItem = {
            type = "function",
            parameters = { "self", "item", "count", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, item = "string", count = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        collectItem = {
            type = "function",
            parameters = { "self", "item", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, item = "string" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        weaken = {
            type = "function",
            parameters = { "self", "percent", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, percent = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        playSound = {
            type = "function",
            parameters = { "self", "file", "volume", "pitch", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, file = "string", volume = "int", pitch = "float" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        stopSound = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        playMusic = {
            type = "function",
            parameters = { "self", "file", "volume", "pitch", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, file = "string", volume = "int", pitch = "float" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        transfer = {
            type = "function",
            parameters = { "self", "map", "x", "y", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, map = "string", x = "int", y = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        placeActor = {
            type = "function",
            parameters = { "self", "event", "x", "y", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", x = "int", y = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        startRoute = {
            type = "function",
            parameters = { "self", "event", "route", "skipBlocked", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", route = "string", skipBlocked = "bool" },
            default = { [1] = "self", [4] = false },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        walkToStair = {
            type = "function",
            parameters = { "self", "event", "stair", "rowOnly", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", stair = "int", rowOnly = "bool" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Started", "Finished", Started = { 0 }, Finished = { 1 } }
        },
        walkThroughTo = {
            type = "function",
            parameters = { "self", "event", "x", "y", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", x = "int", y = "int" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Started", "Finished", Started = { 0 }, Finished = { 1 } }
        },
        waitForRoutes = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        fight = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        openGate = {
            type = "function",
            parameters = { "self", "key", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        playEffect = {
            type = "function",
            parameters = { "self", "event", "animation", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", animation = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        lightning = {
            type = "function",
            parameters = { "self", "returnToStairs", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, returnToStairs = "bool" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        explode = {
            type = "function",
            parameters = { "self", "radius", "animation", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, radius = "int", animation = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        checkDefeat = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        defeat = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        spawnCopies = {
            type = "function",
            parameters = { "self", "event", "count", "x", "y", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", count = "int", x = "int", y = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        fillWithKeys = {
            type = "function",
            parameters = { "self", "event", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setGroupActive = {
            type = "function",
            parameters = { "self", "first", "last", "active", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, first = "int", last = "int", active = "bool" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        changeMonster = {
            type = "function",
            parameters = { "self", "event", "id", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", id = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        refreshDamage = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        openShop = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        startKeyTrial = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        restoreTrialKeys = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        saveTrialHP = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        restoreTrialHP = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        readYellowKeys = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        scatterTrialDoors = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        relocateDoor = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        ascendPassage = {
            type = "function",
            parameters = { "self", "targetFloor", "interval", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, targetFloor = "int", interval = "float" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        transferPassage = {
            type = "function",
            parameters = { "self", "map", "x", "y", "delay", "fade", "hold", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, map = "string", x = "int", y = "int", delay = "float", fade = "float", hold = "float" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        rememberPositions = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        fillWalls = {
            type = "function",
            parameters = { "self", "event", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        copyAround = {
            type = "function",
            parameters = { "self", "event", "radius", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", radius = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        readHighestFloor = {
            type = "function",
            parameters = { "self", "key", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        waitUntilFrame = {
            type = "function",
            parameters = { "self", "frame", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, frame = "int" },
            default = { [1] = "self" },
            ["return"] = { "return", ["return"] = { "Engine", "AsyncOperation" } },
            Latent = true,
            LatentStates = { "Finished", Finished = { true } }
        },
        jumpToPlayer = {
            type = "function",
            parameters = { "self", "event", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        cyclePositions = {
            type = "function",
            parameters = { "self", "events", "jump", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, events = "string", jump = "bool" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        raiseSilverAttack = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setEventSwitch = {
            type = "function",
            parameters = { "self", "event", "key", "value", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", key = "string", value = "bool" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setGateKey = {
            type = "function",
            parameters = { "self", "key", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        visitShop = {
            type = "function",
            parameters = { "self", "rank", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, rank = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        multiplyFlag = {
            type = "function",
            parameters = { "self", "key", "factor", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string", factor = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        readGold = {
            type = "function",
            parameters = { "self", "key", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        payFromVariable = {
            type = "function",
            parameters = { "self", "key", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, key = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        nuclearDamage = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setEventName = {
            type = "function",
            parameters = { "self", "event", "name", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int", name = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setCaptainPitch = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        playCaptainVoice = {
            type = "function",
            parameters = { "self", "file", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, file = "string" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        playerJumpTo = {
            type = "function",
            parameters = { "self", "event", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        jumpToCell = {
            type = "function",
            parameters = { "self", "x", "y", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, x = "int", y = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        jumpRandom = {
            type = "function",
            parameters = { "self", "distance", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, distance = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        coverMap = {
            type = "function",
            parameters = { "self", "event", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, event = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        refreshCaptains = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        smashDamage = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        eraseUntilExit = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TowerEvent", "TowerEvent" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        testRequirement = {
            type = "function",
            parameters = { "self", "test", "amount", self = { "Source.MapActors.TowerEvent", "TowerEvent" }, test = "string", amount = "int" },
            default = { [1] = "self" },
            ["return"] = { "result", result = "bool" },
            ExecSplit = { "Yes", "No", Yes = { true }, No = { false } }
        },
    }
}

return _METADATA
