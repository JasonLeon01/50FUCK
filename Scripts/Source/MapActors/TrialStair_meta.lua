local _METADATA = {
    TrialStair = {
        moduleReturn = true,
        attrs = { "profile" },
        bases = { { "Source.MapActors.Teleporter", "Teleporter" } },
        profile = { type = "string", default = "" },
        onPage1 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        onPage2 = { type = "event", parameters = {}, ["return"] = {}, ExecSplit = { "default", default = "nil" } },
        setFlag = {
            type = "function",
            parameters = { "self", "name", "value", self = { "Source.MapActors.TrialStair", "TrialStair" }, name = "string", value = "int" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        setLocal = {
            type = "function",
            parameters = { "self", "key", "enabled", self = { "Source.MapActors.TrialStair", "TrialStair" }, key = "string", enabled = "bool" },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        queueAscent = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TrialStair", "TrialStair" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        restoreTrialKeys = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TrialStair", "TrialStair" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
        restoreTrialHP = {
            type = "function",
            parameters = { "self", self = { "Source.MapActors.TrialStair", "TrialStair" } },
            default = { [1] = "self" },
            ["return"] = {},
            ExecSplit = { "default", default = "nil" }
        },
    }
}

return _METADATA
